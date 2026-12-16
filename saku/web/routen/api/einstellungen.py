"""Einstellungen für die App: die Felder der Seite Einstellungen mit ihren Optionen, gespeichert über dieselben Prüfer
(kern.FELDER)."""

from flask import Blueprint, abort, request

from saku.db import einstellung
from saku.lernen import tagesziel
from saku.web import BERUFE, db
from saku.web.routen import kern
from saku.web.routen.rechnen import tagesziel as rechnen_ziel

bp = Blueprint("einstellungen", __name__)

TEILE = {"AP1": "AP1 · Teil 1", "AP2": "AP2 · Teil 2"}


def _optionen(auswahl: dict) -> list[dict]:
    return [{"wert": wert, "name": name} for wert, name in auswahl.items()]


def _stand(con) -> dict:
    umfang = con.execute("SELECT beruf, teil FROM v_umfang").fetchone()
    termine = [("AP2", "pruefungstermin"), ("AP1", "pruefungstermin_ap1")]
    return {
        "beruf": umfang["beruf"], "berufe": _optionen(BERUFE),
        "teil": umfang["teil"], "teile": _optionen(TEILE),
        # der gewählte Prüfungsteil zuerst, wie auf der Seite
        "termine": [{"schluessel": schluessel, "teil": teil, "gewaehlt": teil == umfang["teil"],
                     "datum": einstellung(con, schluessel) or None, "info": kern.termin_info(con, schluessel),
                     "vorschlaege": tagesziel.ihk_termine(teil)}
                    for teil, schluessel in sorted(termine, key=lambda t: t[0] != umfang["teil"])],
        "puffer_tage": int(einstellung(con, "puffer_tage", "7") or 7),
        "stationstest_schwelle": float(einstellung(con, "stationstest_schwelle", "0.8") or 0.8),
        "rechnen_ziel": rechnen_ziel(con),
        "farbschema": einstellung(con, "farbschema", "dunkel") or "dunkel", "farbschemas": _optionen(kern.FARBSCHEMAS),
    }


@bp.get("/einstellungen")
def einstellungen():
    return _stand(db())


@bp.post("/einstellungen/<schluessel>")
def speichern(schluessel):
    """{"wert": …} als Text oder Zahl, leer löscht einen Termin; zurück kommen alle Einstellungen (Termine sagen gleich, was sie
    bedeuten). Beruf und Prüfungsteil sind die Schlüssel beruf und teil."""
    if schluessel not in kern.FELDER:
        abort(404, "Diese Einstellung gibt es nicht.")
    con = db()
    rumpf = request.get_json(silent=True)
    wert = rumpf.get("wert") if isinstance(rumpf, dict) else None
    if isinstance(wert, bool) or not isinstance(wert, (str, int, float)) or not kern.setze_feld(con, schluessel, str(wert).strip()):
        abort(400, "Dieser Wert ist hier nicht erlaubt.")
    return _stand(con)
