"""Anmeldung mit Passwort, nur wenn SAKU_PASSWORT gesetzt ist (Saku im Netz, docs/DEPLOY.md); lokal leitet sie nur weiter."""

import hashlib
import hmac
import threading
import time

from urllib.parse import urlsplit

from flask import Blueprint, current_app, redirect, render_template, request, session, url_for

bp = Blueprint("anmeldung", __name__)

VERSUCHE = 5  # Fehlversuche je IP, danach gesperrt …
SPERRE = 15 * 60  # … für so viele Sekunden ab dem ersten
VERZOEGERUNG = 1.0  # Sekunden nach jedem Fehlversuch
_fehlversuche: dict[str, list[float]] = {}  # IP → Zeitpunkte (monotonic), nur im Speicher: ein Neustart vergisst sie
_sperre = threading.Lock()


def _versuch(ip: str) -> bool:
    """Zählt den Versuch dieser IP schon vor dem Vergleich, sonst kämen gleichzeitige Anfragen alle an der Sperre vorbei;
    False, wenn sie gesperrt ist. Abgelaufenes fällt dabei für alle IPs weg."""
    jetzt = time.monotonic()
    with _sperre:
        for schluessel in list(_fehlversuche):
            if not (frisch := [t for t in _fehlversuche[schluessel] if jetzt - t < SPERRE]):
                del _fehlversuche[schluessel]
            else:
                _fehlversuche[schluessel] = frisch
        if len(versuche := _fehlversuche.setdefault(ip, [])) >= VERSUCHE:
            return False
        versuche.append(jetzt)
        return True


def _gleich(eingabe: str, passwort: str) -> bool:
    # in konstanter Zeit, über die Hashes auch unabhängig von der Länge
    return hmac.compare_digest(hashlib.sha256(eingabe.encode()).digest(), hashlib.sha256(passwort.encode()).digest())


def ziel(weiter: str | None) -> str:
    """Wohin nach dem Anmelden: nur ein Pfad in Saku selbst, sonst Heute (kein Weiterleiten auf fremde Adressen)."""
    teile = urlsplit(weiter or "")
    if not weiter or not weiter.startswith("/") or weiter.startswith(("//", "/\\")) or teile.scheme or teile.netloc \
            or any(ord(z) < 32 for z in weiter) or teile.path.startswith("/anmelden"):
        return url_for("heute.index")
    return weiter


MELDUNG = {401: "Das Passwort stimmt nicht.", 429: "Zu viele Versuche. In einer Viertelstunde geht es wieder."}


def versuchen(eingabe: str) -> int:
    """Passwort prüfen, für die Anmeldeseite und die App (api.kern) an einer Stelle, damit die Sperre für beide gilt:
    200 und die Sitzung gilt, 401 falsch, 429 gesperrt (Text dazu in MELDUNG)."""
    ip = request.remote_addr or "?"
    if not _versuch(ip):
        return 429
    if _gleich(eingabe, current_app.config["PASSWORT"]):
        with _sperre:
            _fehlversuche.pop(ip, None)
        session.clear()
        session.permanent = True  # 30 Tage (PERMANENT_SESSION_LIFETIME), sonst endete sie mit dem Browser
        session["angemeldet"] = True
        return 200
    time.sleep(VERZOEGERUNG)
    return 401


@bp.route("/anmelden", methods=["GET", "POST"])
def anmelden():
    weiter = request.values.get("weiter")
    if not current_app.config["PASSWORT"] or session.get("angemeldet"):
        return redirect(ziel(weiter))
    if request.method != "POST":  # auch HEAD (Vorschau, Erreichbarkeits-Prüfung): kein Versuch
        return render_template("anmelden.html", weiter=weiter)
    status = versuchen(request.form.get("passwort", ""))
    if status == 200:
        return redirect(ziel(weiter))
    return render_template("anmelden.html", weiter=weiter, fehler=MELDUNG[status]), status


@bp.post("/abmelden")
def abmelden():
    session.clear()
    return redirect(url_for("anmeldung.anmelden"))
