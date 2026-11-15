"""Groq-Anbindung: Modell-Kette bei 429/Fehlern, SSE-Stream, Nachrichtenformat, Werkzeuge."""

import json

import httpx
import pytest

from saku import config
from saku.sensei import client, groq, werkzeuge

MODELLE = ["openai/gpt-oss-120b", "qwen/qwen3.8-27b", "openai/gpt-oss-20b"]
SCHEMA = {"type": "object", "properties": {"ok": {"type": "boolean"}}, "required": ["ok"], "additionalProperties": False}


@pytest.fixture(autouse=True)
def groq_umgebung(monkeypatch):
    monkeypatch.setattr(config, "KI_ANBIETER", "groq")
    monkeypatch.setattr(config, "GROQ_API_KEY", "test")
    monkeypatch.setattr(config, "API_KEY", "")
    monkeypatch.setattr(config, "GROQ_MODELLE", list(MODELLE))
    groq._gesperrt.clear()
    yield
    groq._gesperrt.clear()


def mock_client(monkeypatch, handler):
    monkeypatch.setattr(groq, "_client", lambda: httpx.Client(transport=httpx.MockTransport(handler)))


def json_antwort(inhalt: str, ein: int = 10, aus: int = 5, finish_reason: str = "stop", tool_calls: list | None = None):
    msg = {"role": "assistant", "content": inhalt}
    if tool_calls is not None:
        msg["tool_calls"] = tool_calls
    return httpx.Response(200, json={
        "choices": [{"message": msg, "finish_reason": finish_reason}],
        "usage": {"prompt_tokens": ein, "completion_tokens": aus},
    })


def test_strukturiert_fallback_und_sperre(con, monkeypatch):
    gesehen = []

    def handler(req: httpx.Request) -> httpx.Response:
        daten = json.loads(req.content)
        modell = daten["model"]
        gesehen.append(modell)
        if modell == "openai/gpt-oss-120b":
            return httpx.Response(429, headers={"retry-after": "30"}, text="rate limit")
        return json_antwort('{"ok": true}', ein=12, aus=4)

    mock_client(monkeypatch, handler)
    ergebnis = client.strukturiert(con, "pruefen", "stark", "System", "Frage 1", SCHEMA)
    assert ergebnis == {"ok": True}
    zeile = con.execute("SELECT modell, tokens_ein, tokens_aus, aus_cache FROM ki_aufruf").fetchone()
    assert tuple(zeile) == ("qwen/qwen3.8-27b", 12, 4, 0)

    # Zweite Anfrage: 120b ist gesperrt, geht direkt an qwen
    client.strukturiert(con, "pruefen", "stark", "System", "Frage 2", SCHEMA)
    assert gesehen == ["openai/gpt-oss-120b", "qwen/qwen3.8-27b", "qwen/qwen3.8-27b"]


def test_alle_modelle_429(con, monkeypatch):
    mock_client(monkeypatch, lambda req: httpx.Response(429, text="limit"))
    with pytest.raises(client.KiFehler):
        client.strukturiert(con, "pruefen", "stark", "System", "Frage", SCHEMA)


def test_ungueltiges_json_wechselt_modell(con, monkeypatch):
    gesehen = []

    def handler(req: httpx.Request) -> httpx.Response:
        modell = json.loads(req.content)["model"]
        gesehen.append(modell)
        if len(gesehen) == 1:
            return json_antwort("{kaputt")
        return json_antwort('{"ok": false}')

    mock_client(monkeypatch, handler)
    assert client.strukturiert(con, "pruefen", "stark", "System", "Frage", SCHEMA) == {"ok": False}
    assert gesehen == ["openai/gpt-oss-120b", "qwen/qwen3.8-27b"]


def test_strukturiert_bilder_abgelehnt(con, monkeypatch):
    aufgerufen = []
    mock_client(monkeypatch, lambda req: aufgerufen.append(req) or json_antwort('{"ok": true}'))
    with pytest.raises(client.KiFehler, match="Claude"):
        client.strukturiert(con, "pruefen", "stark", "System", "Frage", SCHEMA, bilder=[("Zeichnung", b"\x89PNG...")])
    assert aufgerufen == []


def test_stream_sse_und_protokoll(con, monkeypatch):
    sse_zeilen = [
        'data: {"choices": [{"delta": {"reasoning": "denke nach"}}]}',
        'data: {"choices": [{"delta": {"content": "Hallo "}}]}',
        'data: {"choices": [{"delta": {"content": "Welt!"}}]}',
        'data: {"choices": [], "usage": {"prompt_tokens": 20, "completion_tokens": 7}}',
        "data: [DONE]",
    ]
    body = "\n\n".join(sse_zeilen) + "\n\n"
    mock_client(monkeypatch, lambda req: httpx.Response(200, text=body))

    text = "".join(client.stream(con, "tutor", "System", [{"role": "user", "content": "Hi"}]))
    assert text == "Hallo Welt!"
    zeile = con.execute("SELECT zweck, modell, tokens_ein, tokens_aus FROM ki_aufruf").fetchone()
    assert tuple(zeile) == ("tutor", "openai/gpt-oss-120b", 20, 7)


def test_nachrichten_konvertierung_und_kuerzung(monkeypatch):
    umgewandelt = groq.nachrichten("Sys", [
        {"role": "user", "content": [
            {"type": "image", "source": {"type": "base64"}},
            {"type": "text", "text": "Aufgabe 1"},
        ]},
    ])
    assert umgewandelt[0] == {"role": "system", "content": "Sys"}
    assert "[Bild: nur mit Claude sichtbar]" in umgewandelt[1]["content"]
    assert "Aufgabe 1" in umgewandelt[1]["content"]

    monkeypatch.setattr(groq, "MAX_ZEICHEN", 20)
    gekuerzt = groq.nachrichten("Sys", [
        {"role": "user", "content": "A" * 15},
        {"role": "assistant", "content": "B" * 15},
        {"role": "user", "content": "Letzte Frage"},
    ])
    assert [n["role"] for n in gekuerzt] == ["system", "user"]
    assert gekuerzt[-1]["content"] == "Letzte Frage"


def test_werkzeuge_stream_unter_groq(con, monkeypatch):
    anfragen = []

    def handler(req: httpx.Request) -> httpx.Response:
        daten = json.loads(req.content)
        anfragen.append(daten)
        if len(anfragen) == 1:
            return json_antwort("", ein=15, aus=8, tool_calls=[{
                "id": "call_1",
                "type": "function",
                "function": {"name": "zahlensystem_umrechnen", "arguments": '{"zahl": "FF", "von": "hexadezimal"}'},
            }])
        return json_antwort("255 ist FF.", ein=25, aus=6)

    mock_client(monkeypatch, handler)
    ausgabe = "".join(werkzeuge.stream(con, "tutor", "System", [{"role": "user", "content": "Rechne FF um"}]))
    assert "255 ist FF." in ausgabe
    assert len(anfragen) == 2
    tool_nachrichten = [n for n in anfragen[1]["messages"] if n.get("role") == "tool"]
    assert len(tool_nachrichten) == 1
    assert '"dezimal": "255"' in tool_nachrichten[0]["content"]


def test_verfuegbar(monkeypatch):
    monkeypatch.setattr(config, "KI_ANBIETER", "groq")
    monkeypatch.setattr(config, "API_KEY", "")
    monkeypatch.setattr(config, "GROQ_API_KEY", "gsk_test")
    assert client.verfuegbar() is True
    monkeypatch.setattr(config, "GROQ_API_KEY", "")
    assert client.verfuegbar() is False


def test_parameter():
    assert groq._parameter("openai/gpt-oss-120b", "high") == {"reasoning_effort": "high", "include_reasoning": False}
    assert "reasoning_format" not in groq._parameter("openai/gpt-oss-20b", "medium")
    assert groq._parameter("qwen/qwen3.8-27b", "medium") == {"reasoning_effort": "medium", "reasoning_format": "hidden"}
    assert groq._parameter("qwen/qwen3.8-27b", "unbekannt")["reasoning_effort"] == "low"
    assert groq._parameter("qwen/qwen3.8-27b", None)["reasoning_effort"] == "low"
