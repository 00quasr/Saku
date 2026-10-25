"""Saku im Netz unter Last: gleichzeitige Sicherungen nach Mitternacht (Demo-Daten)."""

import threading

from saku import config, db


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
