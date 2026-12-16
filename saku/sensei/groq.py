"""Groq als kostenloser Ersatz für die Claude-API bei Sensei.

Bei einem Limit (429) oder Serverfehler übernimmt das nächste Modell aus config.GROQ_MODELLE.
Bilder werden nicht gesendet, sondern durch einen Text-Platzhalter ersetzt.
"""

import json
import sqlite3
import time
from collections.abc import Callable, Iterator

import httpx

from saku import config
from saku.sensei import client

URL = "https://api.groq.com/openai/v1/chat/completions"
MAX_TOKENS = 4000
MAX_ZEICHEN = 24000
RUNDEN = 5
ERSCHOEPFT = "Groq: alle Modelle sind gerade am Limit oder antworten nicht. Später noch einmal."

_gesperrt: dict[str, float] = {}
_http: httpx.Client | None = None


def _client() -> httpx.Client:
    global _http
    if _http is None:
        _http = httpx.Client(timeout=httpx.Timeout(120, connect=10))
    return _http


def _headers() -> dict[str, str]:
    return {"Authorization": f"Bearer {config.GROQ_API_KEY}"}


def modelle() -> list[str]:
    """Konfigurierte Modelle ohne aktuell wegen Rate-Limit gesperrte."""
    jetzt = time.monotonic()
    for m, bis in list(_gesperrt.items()):
        if bis <= jetzt:
            del _gesperrt[m]
    return [m for m in config.GROQ_MODELLE if m not in _gesperrt]


def _sperren(modell: str, antwort: httpx.Response) -> None:
    try:
        dauer = float(antwort.headers.get("retry-after", 60))
    except (TypeError, ValueError):
        dauer = 60.0
    _gesperrt[modell] = time.monotonic() + max(dauer, 0.0)


def _parameter(modell: str, aufwand: str | None) -> dict:
    param: dict = {"reasoning_effort": aufwand if aufwand in ("low", "medium", "high") else "low"}
    if modell.startswith("openai/gpt-oss"):
        param["include_reasoning"] = False
    else:
        param["reasoning_format"] = "hidden"
    return param


def nachrichten(system: str, nachrichten_: list[dict]) -> list[dict]:
    """Konvertiert Nachrichten im Anthropic-Format in das OpenAI-Format und kappt alte bei Überlänge."""
    liste: list[dict] = []
    for n in nachrichten_:
        inhalt = n.get("content", "")
        if isinstance(inhalt, list):
            teile = []
            for block in inhalt:
                if block.get("type") == "text":
                    teile.append(block.get("text", ""))
                elif block.get("type") == "image":
                    teile.append("[Bild: nur mit Claude sichtbar]")
            inhalt = "\n\n".join(teile)
        liste.append({"role": n["role"], "content": inhalt})
    while len(liste) > 1 and sum(len(n["content"]) for n in liste) > MAX_ZEICHEN:
        liste.pop(0)
    return [{"role": "system", "content": system}, *liste]


def _fehler_weiter(modell: str, antwort: httpx.Response) -> bool:
    status = antwort.status_code
    if status < 400:
        return False
    if status == 429:
        _sperren(modell, antwort)
        return True
    if status in (413, 500, 502, 503):
        return True
    text = antwort.text
    if status == 400 and "json_validate_failed" in text:
        return True
    raise client.KiFehler(f"Groq: {status} {text[:200]}")


def strukturiert(system: str, text: str, schema: dict, aufwand: str | None, max_tokens: int) -> tuple[dict, int, int, str]:
    """Strukturierte JSON-Antwort über die Modell-Kette."""
    msgs = nachrichten(system, [{"role": "user", "content": text}])
    for modell in modelle():
        body = {
            "model": modell,
            "messages": msgs,
            "max_completion_tokens": min(max_tokens, MAX_TOKENS),
            "response_format": {"type": "json_schema", "json_schema": {"name": "antwort", "schema": schema, "strict": False}},
            **_parameter(modell, aufwand),
        }
        try:
            antwort = _client().post(URL, json=body, headers=_headers())
        except httpx.HTTPError:
            continue
        if _fehler_weiter(modell, antwort):
            continue
        daten_roh = antwort.json()
        wahl = daten_roh["choices"][0]
        if wahl.get("finish_reason") == "length":
            continue
        try:
            daten = json.loads(wahl["message"].get("content") or "")
        except (json.JSONDecodeError, TypeError):
            continue
        usage = daten_roh.get("usage") or {}
        return daten, usage.get("prompt_tokens", 0), usage.get("completion_tokens", 0), modell
    raise client.KiFehler(ERSCHOEPFT)


def _runde_mit_werkzeugen(msgs: list[dict], aufwand: str | None, max_tokens: int, werkzeuge: list[dict]) -> tuple[dict, int, int, str]:
    for modell in modelle():
        body = {
            "model": modell,
            "messages": msgs,
            "max_completion_tokens": min(max_tokens, MAX_TOKENS),
            "tools": werkzeuge,
            **_parameter(modell, aufwand),
        }
        try:
            antwort = _client().post(URL, json=body, headers=_headers())
        except httpx.HTTPError:
            continue
        if _fehler_weiter(modell, antwort):
            continue
        daten_roh = antwort.json()
        usage = daten_roh.get("usage") or {}
        return daten_roh["choices"][0]["message"], usage.get("prompt_tokens", 0), usage.get("completion_tokens", 0), modell
    raise client.KiFehler(ERSCHOEPFT)


def stream(con: sqlite3.Connection, zweck: str, system: str, nachrichten_: list[dict], *,
           aufwand: str | None = "medium", max_tokens: int = 16000,
           werkzeuge: list[dict] | None = None, ausfuehren: Callable[[str, str], str] | None = None) -> Iterator[str]:
    """Text-Stream über SSE oder Werkzeug-Schleife über die Modell-Kette."""
    msgs = nachrichten(system, nachrichten_)
    if werkzeuge:
        for _ in range(RUNDEN):
            msg, ein, aus, modell = _runde_mit_werkzeugen(msgs, aufwand, max_tokens, werkzeuge)
            inhalt = msg.get("content") or ""
            if inhalt:
                yield inhalt
            client._protokoll(con, zweck, modell, ein, aus, False)
            aufrufe = msg.get("tool_calls") or []
            if not aufrufe:
                return
            msgs.append({"role": "assistant", "content": inhalt, "tool_calls": aufrufe})
            for call in aufrufe:
                fn = call["function"]
                msgs.append({
                    "role": "tool",
                    "tool_call_id": call["id"],
                    "content": ausfuehren(fn["name"], fn["arguments"]) if ausfuehren else "",
                })
            yield "\n\n"
        raise client.KiFehler("Sensei hat zu oft gerechnet und keine Antwort gegeben.")

    for modell in modelle():
        body = {
            "model": modell,
            "messages": msgs,
            "max_completion_tokens": min(max_tokens, MAX_TOKENS),
            "stream": True,
            "stream_options": {"include_usage": True},
            **_parameter(modell, aufwand),
        }
        gesendet = False
        try:
            with _client().stream("POST", URL, json=body, headers=_headers()) as antwort:
                if antwort.status_code != 200:
                    antwort.read()
                    if _fehler_weiter(modell, antwort):
                        continue
                ein, aus = 0, 0
                for zeile in antwort.iter_lines():
                    if not zeile.startswith("data: "):
                        continue
                    nutzlast = zeile[6:].strip()
                    if nutzlast == "[DONE]":
                        break
                    chunk = json.loads(nutzlast)
                    # Groq liefert den Verbrauch je nach Version in usage oder in x_groq.usage
                    usage = chunk.get("usage") or (chunk.get("x_groq") or {}).get("usage")
                    if usage:
                        ein = usage.get("prompt_tokens", 0)
                        aus = usage.get("completion_tokens", 0)
                    choices = chunk.get("choices") or []
                    if choices:
                        stueck = (choices[0].get("delta") or {}).get("content")
                        if stueck:
                            gesendet = True
                            yield stueck
                client._protokoll(con, zweck, modell, ein, aus, False)
                return
        except httpx.HTTPError as fehler:
            if gesendet:
                raise client.KiFehler(f"Groq-Stream abgebrochen: {fehler}") from fehler
            continue
    raise client.KiFehler(ERSCHOEPFT)
