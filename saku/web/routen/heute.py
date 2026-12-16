"""Heute 今日: Was mache ich jetzt? Tagesziel, Countdown, Prüfungsreife, nächste Station.
Beim ersten Start führt /willkommen einmal durch Saku."""

from datetime import date, datetime, time, timedelta

from flask import Blueprint, abort, make_response, redirect, render_template, request, url_for
from markupsafe import Markup

from saku.db import einstellung, setze_einstellung
from saku.lernen import fahrplan, karten, operatoren, pfad, rueckblick, simulation, tagesziel
from saku.lernen import kalender as ics
from saku.web import db
from saku.web.routen.bunseki import THEMEN_ZAHLEN, dauerbrenner, termin_name
from saku.web.routen.rechnen import heute_gerechnet, komma, tagesziel as rechnen_ziel, zahl

bp = Blueprint("heute", __name__)

# „Neu in Saku“ auf Heute: eine neue Marke, sobald es wieder Neues vorzustellen gibt
NEU_IN_SAKU = "2026-10-25"  # neue Marke: wer „Verstanden“ geklickt hat, sieht die Karte für das Neue noch einmal


TERMIN_VORBEI = "Der Termin liegt hinter dir."  # auf Heute und im Fahrplan


def begruessung(stunde: int) -> tuple[str, str]:
    """Japanischer Gruß nach Uhrzeit, immer mit deutscher Übersetzung."""
    if 4 <= stunde < 11:
        return "おはよう", "Guten Morgen"
    if 11 <= stunde < 18:
        return "こんにちは", "Hallo"
    return "こんばんは", "Guten Abend"


TAGE = "MDMDFSS"  # Wochentage als Buchstabe, Montag zuerst
WOCHENTAGE = ["Montag", "Dienstag", "Mittwoch", "Donnerstag", "Freitag", "Samstag", "Sonntag"]
MONATE = ["Januar", "Februar", "März", "April", "Mai", "Juni", "Juli", "August", "September", "Oktober", "November", "Dezember"]


def datum_lang(tag: date) -> str:
    return f"{WOCHENTAGE[tag.weekday()]}, {tag.day}. {MONATE[tag.month - 1]}"


def anzahl(n: int, eins: str, viele: str) -> str:
    """„1 Tag“, „3 Tage“."""
    return f"{n} {eins if n == 1 else viele}"


def pruefungsteil(con) -> str:
    return con.execute("SELECT teil FROM v_umfang").fetchone()[0]


def kalender(con, heute: date, wochen: int = 20) -> list[list[dict]]:
    """Lerntage der letzten Wochen, je Woche Montag bis Sonntag; stufe 0 bis 4 nach Anzahl Übungen (Bewertungen und
    Rechenaufgaben, v_lerntage.bewertungen)."""
    tage = {z["tag"]: z["bewertungen"] for z in con.execute("SELECT tag, bewertungen FROM v_lerntage")}
    start = heute - timedelta(days=heute.weekday() + 7 * (wochen - 1))
    raster = []
    for w in range(wochen):
        woche = []
        for d in range(7):
            tag = start + timedelta(days=7 * w + d)
            n = tage.get(tag.isoformat(), 0)
            woche.append({"tag": tag, "n": n, "zukunft": tag > heute,
                          "stufe": 0 if not n else 1 if n < 6 else 2 if n < 16 else 3 if n < 31 else 4})
        raster.append(woche)
    return raster


def leer(con) -> bool:
    """Noch keine Teilaufgaben: Heute und der Fahrplan zeigen dann nur, wie es losgeht (Seite und App)."""
    return not con.execute("SELECT 1 FROM teilaufgabe LIMIT 1").fetchone()


@bp.get("/")
def index():
    con = db()
    if leer(con):
        return render_template("heute/index.html", leer=True)
    if einstellung(con, "einfuehrung") != "gesehen":
        if request.headers.get("HX-Request"):  # geboostet aus der Seitenleiste: die Tour braucht die ganze Seite
            antwort = make_response("", 204)
            antwort.headers["HX-Redirect"] = url_for("heute.willkommen")
            return antwort
        return redirect(url_for("heute.willkommen"))
    return render_template("heute/index.html", **uebersicht(con))


def uebersicht(con) -> dict:
    """Alles, was Heute zeigt, Zahlen und fertige Sätze: die Seite und die Schnittstelle der App (api/heute.py) lesen dieselben
    Werte. Sätze mit einer Zahl in Tabellenziffern sind Markup, die App nimmt sie mit striptags()."""
    heute = date.today()
    ziel = tagesziel.tagesziel(con)
    prozent, mankai = tagesziel.pruefungsreife(con)
    stationen = pfad.stationen(con)
    station = next((s for s in stationen if s["aktuell"]), None)
    raster = kalender(con, heute)
    woche = [t for w in raster[-2:] for t in w if not t["zukunft"]][-7:]
    for t in woche:
        t |= {"buchstabe": TAGE[t["tag"].weekday()], "text": f"{t['tag']:%d.%m.}: {anzahl(t['n'], 'Übung', 'Übungen')}"}
    # Wo die meisten Punkte noch nicht sitzen: erst Wackeliges, dann große offene Themen
    themen = con.execute(
        "SELECT thema_id, name, punkte_gesamt, punkte_rot, punkte_gelb, punkte_gruen, beherrschung FROM v_thema_lernstand "
        "WHERE ebene = 2 AND punkte_gesamt > 0 "
        "ORDER BY punkte_rot DESC, punkte_gesamt - punkte_gruen - 0.5 * punkte_gelb DESC LIMIT 4").fetchall()
    termin = einstellung(con, tagesziel.termin_schluessel(con))
    tage, teil = tagesziel.tage_bis_pruefung(con), pruefungsteil(con)
    rot = con.execute("SELECT COUNT(*) FROM karte WHERE status = 'rot' "
                      "AND teilaufgabe_id IN (SELECT teilaufgabe_id FROM v_teilaufgabe)").fetchone()[0]
    grundwissen = karten.begriffe(con, [])
    # grobe Schätzung: neue Teilaufgaben brauchen länger als Wiederholungen
    minuten = 4 * ziel["neu_offen"] + 2 * ziel["wdh_offen"]
    if ziel["erreicht"]:
        satz = "Für heute ist alles geschafft."
    else:
        satz = anzahl(ziel["neu_offen"], "neue Teilaufgabe", "neue Teilaufgaben") + (
            f" und {anzahl(ziel['wdh_offen'], 'Wiederholung', 'Wiederholungen')}" if ziel["wdh_offen"] else "") + f", etwa {minuten} Minuten."
    if tage is None:
        termin_text = f"Wann ist deine {teil}?"
    elif tage >= 0:
        termin_text = f"{'Tag' if tage == 1 else 'Tage'} bis zur {teil}"
    else:
        termin_text = TERMIN_VORBEI
    # Rechnen hat ein eigenes kleines Ziel (Einstellungen, 0 = aus); ohne Ziel zeigt Heute, was gerechnet wurde
    gerechnet, ziel_rechnen = heute_gerechnet(con), rechnen_ziel(con)
    if ziel_rechnen:
        rechnen = {"satz": Markup("Rechnen %s") % zahl(f"{gerechnet[0]} / {ziel_rechnen}"), "pfad": url_for("rechnen.gemischt")}
    elif gerechnet[0]:
        rechnen = {"satz": Markup("Heute gerechnet: %s") % zahl(f"{gerechnet[0]} · {round(100 * gerechnet[1] / gerechnet[0])} %"),
                   "pfad": url_for("rechnen.index")}
    else:
        rechnen = None
    if mankai:
        reife_satz = "Volle Blüte, prüfungsreif"  # im Web hinter dem Kanji 満開, deshalb ohne Punkt
    elif prozent >= 80:
        reife_satz = "Fast da: noch zwei bestandene Simulationen in Folge."
    elif prozent > 0:
        reife_satz = "Anteil der Prüfungspunkte, die bei dir sitzen."
    else:
        reife_satz = "Zählt die Punkte, die bei dir sicher sitzen."
    von = max(station["position"] - 2, 0) if station else 0
    serie = tagesziel.lernserie(con)
    return dict(
        gruss=begruessung(datetime.now().hour),
        datum=datum_lang(heute),
        datum_iso=heute.isoformat(),
        satz=satz,
        weiter={"titel": "Weiter üben", "pfad": url_for("keiko.index", extra=1)} if ziel["erreicht"]
        else {"titel": "Los geht’s", "pfad": url_for("keiko.index")},
        knoepfe=[{"titel": f"{titel} · {n}", "pfad": pfad_} for titel, n, pfad_ in (
            ("Fehlerkorb", rot, url_for("keiko.index", modus="fehler")),
            ("Grundwissen", grundwissen["faellig"], url_for("keiko.grundwissen"))) if n],
        termin=termin,
        termin_lang=datum_lang(date.fromisoformat(termin)).split(", ")[1] + f" {termin[:4]}" if termin else "",
        termin_text=termin_text,
        reife=con.execute("SELECT neu, rot, gelb, gruen FROM v_pruefungsreife").fetchone(),
        reife_satz=reife_satz,
        tage=tage,
        ziel=ziel,
        rot=rot,
        minuten=minuten,
        prozent=prozent,
        mankai=mankai,
        stationen=stationen,
        station=station,
        station_text=f"{station['sicher']} von {station['gesamt']} Teilaufgaben sicher" if station else None,
        steine=stationen[von:von + 7],  # die Station davor und die danach
        lernserie=serie,
        lernserie_satz=Markup("%s %s in Folge") % (zahl(serie), "Tag" if serie == 1 else "Tage"),
        woche=woche,
        kalender=raster,
        themen=themen,
        luecken=luecken(con),
        laufend=simulation.laufende(con),
        gerechnet=gerechnet,
        rechnen_ziel=ziel_rechnen,
        rechnen=rechnen,
        # nur für alle, die schon gelernt haben; wer gerade die Einführung gemacht hat, kennt alles
        neu=NEU_IN_SAKU if einstellung(con, "neu_gesehen") != NEU_IN_SAKU
        and con.execute("SELECT 1 FROM bewertung LIMIT 1").fetchone() else None,
        rueckblick=rueckblick.woche(con),
    )


@bp.app_template_global()
def wochenrueckblick(w: dict | None) -> dict | None:
    """Der Wochenrückblick (lernen/rueckblick.woche) in Zahlen und Worten, für heute/_woche.html (Heute, Verlauf) und die App."""
    if not w:
        return None
    pfeil = "↑" if w["n"] > w["davor"] else "↓" if w["n"] < w["davor"] else "="
    zahlen = [{"zahl": w["n"], "text": "Bewertung" if w["n"] == 1 else "Bewertungen",
               "zusatz": Markup('<span aria-hidden="true">%s</span> Vorwoche %s') % (pfeil, w["davor"])},
              {"zahl": w["sicher"], "text": "sicher geworden", "zusatz": None},
              {"zahl": f"{round(100 * w['quote'])} %", "text": "gewusst ✓", "zusatz": None}]
    gerechnet, richtig = w["rechnen"]
    if gerechnet:
        zahlen.append({"zahl": gerechnet, "text": "gerechnet", "zusatz": f"{round(100 * richtig / gerechnet)} % richtig"})

    def thema(t: dict | None) -> dict | None:
        return t and {"name": t["name"], "text": f"{round(100 * t['quote'])} % ✓", "pfad": url_for("keiko.index", thema=t["id"])}
    return {"zahlen": zahlen, "staerkstes": thema(w["staerkstes"]), "schwaechstes": thema(w["schwaechstes"])}


@bp.get("/fahrplan", endpoint="fahrplan")  # die Funktion heißt anders als das Modul fahrplan
def fahrplan_seite():
    """Fahrplan bis zur Prüfung: Prognose der Wiederholungen, Tempo, Abdeckung nach Prüfungsgewicht, was am meisten bringt."""
    con = db()
    if leer(con):
        return render_template("heute/fahrplan.html", leer=True)
    return render_template("heute/fahrplan.html", **fahrplan_werte(con, 30 if request.args.get("tage") == "30" else 14))


def fahrplan_werte(con, spanne: int) -> dict:
    """Alles, was der Fahrplan zeigt, Zahlen und fertige Sätze, für die Seite und die Schnittstelle der App (api/heute.py)."""
    heute = date.today()
    ziel = tagesziel.tagesziel(con, heute)
    tage, ap1 = tagesziel.tage_bis_pruefung(con, heute), einstellung(con, "teil") == "AP1"
    kennzahlen = [] if tage is None or tage < 0 else [
        {"etikett": "Bis zur Prüfung", "zahl": tage, "text": "Tag" if tage == 1 else "Tage"},
        {"etikett": "Lerntage", "zahl": tagesziel.lerntage(con, heute), "text": f"nach {einstellung(con, 'puffer_tage', '7')} Tagen Puffer"},
        {"etikett": "Tempo heute", "zahl": ziel["neu"], "text": "neue laut Tagesziel"}]
    prognose = fahrplan.prognose(con, heute, spanne, ziel)
    for t in prognose:
        text = f"{t['tag']:%d.%m.}: {anzahl(t['wdh'], 'Wiederholung', 'Wiederholungen')}, {t['neu']} neue"
        t |= {"buchstabe": TAGE[t["tag"].weekday()], "text": text,
              "vorgelesen": ("Heute, " if t["heute"] else "") + text + (", Prüfung" if t["pruefung"] else "")}
    abdeckung = fahrplan.abdeckung(con)
    gesamt = abdeckung["gesamt"]
    for a in (gesamt, *abdeckung["bereiche"], *(th for b in abdeckung["bereiche"] for th in b["themen"])):
        a["text"] = f"{round(a['sicher'])} % sicher · {round(a['punkte'])} P."
    gesamt["satz"] = Markup("%s der Prüfungspunkte sitzen sicher%s.") % (
        zahl(f"{round(gesamt['sicher'])} %"), f", {round(gesamt['aufbau'])} % sind im Aufbau" if gesamt["aufbau"] >= 0.5 else "")
    return dict(
        titel=f"Bis zur {pruefungsteil(con)}",
        kennzahlen=kennzahlen,  # leer ohne kommenden Termin, dann sagt hinweis, warum
        hinweis=None if kennzahlen else "Noch kein Prüfungstermin." if tage is None else TERMIN_VORBEI,
        spanne=spanne,
        tage=tage,
        prognose=prognose,
        tempo=tempo_saetze(fahrplan.tempo(con, heute)),
        abdeckung=abdeckung,
        gewinn=[th | {"punkte": f"+{round(th['gewinn'])} P.",
                      "text": f"{anzahl(th['teilaufgaben'], 'Teilaufgabe', 'Teilaufgaben')} · zuletzt {termin_name(th['letzter_termin'], ap1)}"
                              f" · {round(100 * th['beherrschung'])} % Lernstand"} for th in fahrplan.gewinn(con)],
    )


def tempo_saetze(t: dict) -> dict:
    """Tempo und Prognose in Sätzen (t aus fahrplan.tempo): titel, mit Tempo der satz, klein und ohne Termin der hinweis."""
    schnitt = "" if t["schnitt"] is None else komma(round(t["schnitt"], 1))
    bis = f" Mit {t['noetig']} am Tag schaffst du es bis {t['letzter']:%d.%m.%Y}." if t["termin"] else ""
    satz = None
    if not t["rest"]:
        titel, klein = "Alles einmal gesehen.", "Jede Teilaufgabe im Umfang hast du schon geübt. Jetzt zählen die Wiederholungen."
    elif t["schnitt"] is None:
        titel = "Noch kein Tempo."
        klein = f"Nach deinem ersten Lerntag rechnet Saku hier hoch, wann du alle {t['rest']} neuen Teilaufgaben gesehen hast." + (
            f" Für deinen Termin reichen {t['noetig']} am Tag." if t["termin"] else "")
    else:
        titel = Markup("%s neue am Tag") % zahl(schnitt)
        if not t["fertig"]:
            satz = "In deinen letzten Lerntagen kamen keine neuen dazu." + bis
        else:
            satz = f"Bei {schnitt} neuen am Tag bist du am {t['fertig']:%d.%m.%Y} durch"
            if t["termin"]:
                abstand = t["abstand"]
                satz += " – " + (f"{anzahl(abstand, 'Tag', 'Tage')} vor der Prüfung" if abstand > 0
                                 else f"{anzahl(-abstand, 'Tag', 'Tage')} nach der Prüfung" if abstand < 0 else "am Tag der Prüfung") + "."
                satz += bis if t["fertig"] > t["letzter"] else " Danach bleibt Zeit für Wiederholungen und Simulationen."
            else:
                satz += "."
        klein = f"Schnitt der letzten {anzahl(t['lerntage'], 'Lerntag', 'Lerntage')} · noch {t['rest']} neue" + (
            f" · letzter Lerntag vor dem Puffer {t['letzter']:%d.%m.}" if t["termin"] else "")
    hinweis = None if t["termin"] else Markup('<a href="%s">Trag deinen Prüfungstermin ein</a>, dann vergleicht Saku dein Tempo mit dem '
                                              'Termin.') % url_for("kern.einstellungen", _anchor="termin")
    return {"titel": titel, "satz": satz, "klein": klein, "hinweis": hinweis}


@bp.get("/fahrplan.ics")
def fahrplan_kalender():
    """Fahrplan zum Importieren in den Kalender; lernen=1 mit uhrzeit (HH:MM) und dauer (Minuten) für den täglichen Lern-Termin."""
    con = db()
    heute = date.today()
    lernen = None
    if request.args.get("lernen"):
        try:
            uhrzeit = time.fromisoformat(request.args.get("uhrzeit") or "18:00").replace(tzinfo=None, second=0, microsecond=0)
            minuten = int(request.args.get("dauer") or 30)
        except ValueError:
            abort(400)
        if not 5 <= minuten <= 240:
            abort(400)
        lernen = ics.lern_termin(heute, uhrzeit, minuten, tagesziel.tage_bis_pruefung(con, heute))
    return ics.datei(fahrplan.meilensteine(con, heute), lernen), 200, {
        "Content-Type": "text/calendar; charset=utf-8", "Content-Disposition": "attachment; filename=saku-fahrplan.ics"}


def luecken(con) -> list[dict]:
    """Was in Sensei-Bewertungen fehlte, gruppiert nach Operator und Thema; Beispiel ist die jüngste Lücke."""
    zeilen = con.execute(
        "SELECT l.operator, th.id AS thema_id, th.name, COUNT(DISTINCT l.teilaufgabe_id) AS n, MAX(l.id) AS juengste, l.text AS beispiel "
        "FROM luecke l JOIN v_teilaufgabe v ON v.teilaufgabe_id = l.teilaufgabe_id "
        "JOIN teilaufgabe_thema tt ON tt.teilaufgabe_id = l.teilaufgabe_id "
        "JOIN thema u ON u.id = tt.thema_id JOIN thema th ON th.id = COALESCE(CASE u.ebene WHEN 3 THEN u.eltern_id END, u.id) "
        "GROUP BY l.operator, th.id ORDER BY n DESC, juengste DESC LIMIT 4").fetchall()
    return [dict(z) | {"operator": operatoren.OPERATOREN.get(z["operator"], ("Antwort",))[0]} for z in zeilen]


@bp.post("/termin")
def termin():
    """Prüfungstermin direkt auf Heute eintragen."""
    try:
        termin_setzen(db(), request.form.get("pruefungstermin", "").strip())
    except ValueError:
        abort(400)
    return redirect(url_for("heute.index"))


def termin_setzen(con, wert: str) -> None:
    """Termin des gewählten Prüfungsteils eintragen; ValueError, wenn wert kein Datum ist."""
    date.fromisoformat(wert)
    setze_einstellung(con, tagesziel.termin_schluessel(con), wert)


def _termin(con) -> dict:
    return {"termin": einstellung(con, tagesziel.termin_schluessel(con)), "tage": tagesziel.tage_bis_pruefung(con),
            "ziel": tagesziel.tagesziel(con), "puffer": einstellung(con, "puffer_tage", "7")}


@bp.get("/willkommen")
def willkommen():
    con = db()
    if leer(con):
        return redirect(url_for("heute.index"))
    zahlen = con.execute(f"""SELECT
        (SELECT COUNT(DISTINCT termin_index) FROM v_teilaufgabe) AS termine,
        (SELECT COUNT(*) FROM v_teilaufgabe) AS teilaufgaben,
        {THEMEN_ZAHLEN},
        (SELECT COUNT(*) FROM v_station) AS stationen""").fetchone()
    # Dauerbrenner nach Punkten: so mischen sich die Prüfungsbereiche, statt dass WiSo mit 100 % vorn liegt
    themen = sorted(dauerbrenner(con), key=lambda t: -t["punkte"])[:5]
    fragen = ([f"Was wurde zu {themen[0]['name']} schon gefragt?"] if themen else []) + [
        "Wie gehe ich an eine Pseudocode-Aufgabe heran?", "Erklär mir die Normalisierung bis zur 3. NF."]
    return render_template("heute/willkommen.html", zahlen=zahlen, themen=themen, fragen=fragen,
                           stationen=pfad.stationen(con)[:4], **_termin(con))


@bp.post("/willkommen/termin")
def willkommen_termin():
    con = db()
    termin = request.form.get("pruefungstermin", "").strip()
    try:
        if termin:
            date.fromisoformat(termin)
    except ValueError:
        abort(400)
    setze_einstellung(con, tagesziel.termin_schluessel(con), termin)
    return render_template("heute/_termin.html", **_termin(con))


@bp.post("/willkommen/umfang")
def willkommen_umfang():
    """Tour: Beruf und Prüfungsteil wählen; zurück kommt, was der Termin dafür bedeutet."""
    con = db()
    for schluessel, erlaubt in (("beruf", ("1201", "1202")), ("teil", ("AP1", "AP2"))):
        wert = request.form.get(schluessel)
        if wert not in erlaubt:
            abort(400)
        setze_einstellung(con, schluessel, wert)
    return render_template("heute/_termin.html", **_termin(con))


@bp.post("/willkommen/fertig")
def willkommen_fertig():
    con = db()
    setze_einstellung(con, "einfuehrung", "gesehen")
    setze_einstellung(con, "neu_gesehen", NEU_IN_SAKU)
    station = next((s for s in pfad.stationen(con) if s["aktuell"]), None)
    if request.form.get("ziel") == "station" and station:
        return redirect(url_for("michi.station", station_id=station["id"]))
    return redirect(url_for("heute.index"))
