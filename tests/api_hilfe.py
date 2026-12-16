"""Beispielantworten der Schnittstelle (docs/API.md) für die Swift-Tests: pytest prüft, dass ein abgelegtes Beispiel noch
die Gestalt der echten Antwort hat, `swift test` prüft, dass die App es lesen kann. Nur Demo-Daten."""

import json
import os
from pathlib import Path

BEISPIELE = Path(__file__).parent.parent / "ios/SakuKern/Tests/SakuKernTests/Beispiele"


def gleiche_gestalt(a, b) -> bool:
    """Gleiche Schlüssel und Typen; Werte sind egal, null passt zu allem, von Listen zählt der erste Eintrag."""
    if a is None or b is None:
        return True
    if isinstance(a, dict) and isinstance(b, dict):
        return a.keys() == b.keys() and all(gleiche_gestalt(a[k], b[k]) for k in a)
    if isinstance(a, list) and isinstance(b, list):
        return not a or not b or gleiche_gestalt(a[0], b[0])
    if isinstance(a, bool) or isinstance(b, bool):
        return type(a) is type(b)
    return type(a) is type(b) or (isinstance(a, (int, float)) and isinstance(b, (int, float)))


def beispiel(antwort, name: str):
    """Antwort des Testclients als Beispiele/<name>.json ablegen, wenn es fehlt, sonst die Gestalt vergleichen; gibt das
    JSON zurück. Nach einer gewollten Änderung neu schreiben: SAKU_BEISPIELE=schreiben python -m pytest tests/test_api_*.py"""
    assert antwort.status_code == 200, antwort.get_data(as_text=True)
    daten = antwort.get_json()
    datei = BEISPIELE / f"{name}.json"
    if os.environ.get("SAKU_BEISPIELE") == "schreiben" or not datei.exists():
        datei.parent.mkdir(parents=True, exist_ok=True)
        datei.write_text(json.dumps(daten, ensure_ascii=False, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    assert gleiche_gestalt(json.loads(datei.read_text(encoding="utf-8")), daten), \
        f"{datei.name} passt nicht mehr zur Antwort: Swift-Modell anpassen und das Beispiel neu schreiben (SAKU_BEISPIELE=schreiben)"
    return daten
