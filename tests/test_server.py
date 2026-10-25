"""Saku im Netz unter Last: gleichzeitige Sicherungen nach Mitternacht, große Zeichnungen (Demo-Daten, keine KI)."""

import base64
import threading

import pytest

from saku import config, db
from saku.sensei import client as ki
from saku.web.routen import sensei


def test_gleichzeitige_sicherungen(daten, monkeypatch):
    """Im Server sichert jede Anfrage, bis die von heute da ist: zwei gleichzeitige dürfen sich nicht die Teildatei
    wegnehmen oder eine halbe umbenennen, sonst fehlt die Sicherung des Tages für immer."""
    echt, beide = db.kopieren, threading.Barrier(2)

    def langsam(quelle, ziel):  # beide kopieren, bevor eine umbenennt
        echt(quelle, ziel)
        beide.wait(timeout=10)

    monkeypatch.setattr(db, "kopieren", langsam)
    fehler = []

    def sichern():
        try:
            db.sichern(config.db_pfad(daten))
        except Exception as f:
            fehler.append(f)

    laeufe = [threading.Thread(target=sichern) for _ in range(2)]
    for lauf in laeufe:
        lauf.start()
    for lauf in laeufe:
        lauf.join()
    assert not fehler
    ordner = daten / "backups"
    assert not list(ordner.glob("*.teil")) and len(sicherungen := list(ordner.glob("saku-*.db"))) == 1
    kopie = db.verbinden(sicherungen[0])
    assert kopie.execute("PRAGMA integrity_check").fetchone()[0] == "ok"
    assert kopie.execute("SELECT COUNT(*) FROM teilaufgabe").fetchone()[0] == 14
    kopie.close()


@pytest.mark.parametrize("art", ["application/x-www-form-urlencoded", "multipart/form-data"])
def test_zeichnung_ueber_500_kb(app, monkeypatch, art):
    """Flask nimmt Formularfelder ohne Datei nur bis 500 kB (MAX_FORM_MEMORY_SIZE, bei multipart); die Zeichnung kommt
    als data-URL und darf 5 MB haben. htmx schickt sie heute urlencoded, ein Formular mit enctype multipart."""
    def verboten(*_a, **_k):
        raise AssertionError("KI-Aufruf im Test")
    for name in ("_api", "_claude_code", "stream", "strukturiert"):
        monkeypatch.setattr(ki, name, verboten)
    erhalten = []

    def bewerten(_con, _t, _antwort, _rolle, zeichnung):
        erhalten.append(zeichnung)
        raise ki.KiFehler("nicht erreichbar")

    monkeypatch.setattr(sensei, "_bewerten", bewerten)
    app.config["SENSEI_BEREIT"] = True
    bild = b"\xff\xd8\xff" + bytes(1024 * 1024)
    zeichnung = "data:image/jpeg;base64," + base64.b64encode(bild).decode()
    antwort = app.test_client().post("/sensei/pruefen", data={"teilaufgabe": "1", "zeichnung": zeichnung},
                                          content_type=art)
    assert antwort.status_code == 200 and erhalten == [bild]
