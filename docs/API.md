# Schnittstelle für die iOS-App

Die iOS-App (`ios/`) ist eine native Oberfläche in SwiftUI. Gerechnet wird weiter auf dem Server: Die App spricht über
JSON unter `/api` mit derselben Flask-App, die auch die Web-Oberfläche ausliefert (lokal oder im Netz, [DEPLOY.md](DEPLOY.md)).

```mermaid
flowchart LR
    A[iOS-App · SwiftUI] -- "JSON /api/…" --> F[Flask]
    A -- "Inhalts-Dokumente, Bilder" --> F
    F --> L[saku/lernen · dieselbe Logik wie die Web-Oberfläche]
    L --> DB[(saku.db)]
```

## Grundsätze

- **Der Server rechnet und formuliert, die App zeigt an.** Tagesziel, FSRS, Noten, Prüfen von Antworten und fertige Sätze
  („wieder dran in 3 Tagen“) kommen vom Server, aus denselben Funktionen wie die Web-Oberfläche. Keine Lernlogik in Swift.
- **Eine Stelle für die Logik.** Eine JSON-Route ruft dieselbe Funktion auf wie die HTML-Route daneben. Steckt die Logik
  noch in der HTML-Route, wird sie herausgezogen und von beiden benutzt; das Verhalten der Web-Oberfläche bleibt gleich.
- **Reicher Inhalt als Dokument.** Aufgaben, Lösungshinweise, Rechenwege und Wissensseiten enthalten Tabellen, Code,
  Formeln, Diagramme und Bildausschnitte. Sie kommen als fertiges HTML-Dokument in Feldern, die auf `_html` enden, und
  die App zeigt sie in der `InhaltAnsicht`. Alles drumherum (Navigation, Listen, Eingaben, Knöpfe, Uhr, Kennzahlen) ist nativ.

## Regeln

| Thema | Regel |
|---|---|
| Adressen | `/api/<bereich>/…`, GET liest, POST ändert (Rumpf als JSON) |
| Schlüssel | deutsch, `snake_case`; in Swift `camelCase` (`teilaufgabe_id` → `teilaufgabeId`) |
| Fehler | `{"fehler": "Ein ganzer Satz."}` mit Status 400, 401, 404, 429 oder 503 (Sensei nicht erreichbar); die App zeigt den Satz |
| Anmeldung | Sitzungs-Cookie wie im Browser; ohne Sitzung antwortet `/api/…` mit 401 statt einer Weiterleitung |
| Datum | `JJJJ-MM-TT`, Zeitpunkte ISO 8601; Texte wie „in 3 Tagen“ zusätzlich fertig vom Server |
| Inhalt | Felder auf `_html`: ganzes Dokument (`api.dokument`, `api.baustein`, `api.prosa`) oder `null` |
| Verweise | Sprünge in andere Bereiche als Web-Pfad (`url_for`), z. B. `"/keiko/?thema=12"`; die App öffnet ihn mit `wegweiser.oeffne` |
| Status | Fahrschul-Status als `"neu"`, `"rot"`, `"gelb"`, `"gruen"` (`Statuspunkt`) |
| Keine Daten als Schlüssel | Die Übersetzung `snake_case` ↔ `camelCase` schreibt auch Schlüssel von Wörterbüchern um (`"A"` → `"a"`). Feldnamen, Positionen und Ähnliches deshalb als Liste von Paaren (`[{"name": "A", "wert": "5"}]`) |
| Zustand einer Runde | Was die Web-Oberfläche in versteckten Formularfeldern trägt (Runde in Üben, Sprint), kommt als Objekt `zustand` und geht bei jedem POST unverändert zurück |
| Sätze mit Zahlen | Im Web sind sie Markup (Zahl in Tabellenziffern); die Schnittstelle nimmt dieselbe Funktion und `.striptags()` |
| Dateinamen | Swift-Dateien und Typen heißen im ganzen App-Target eindeutig, am einfachsten mit dem Bereich vorn (`UebenKarte`, `RechnenAnsicht`) |

## Aufbau

| Ort | Inhalt |
|---|---|
| `saku/web/routen/api/__init__.py` | Blueprint `/api`, Fehler als JSON, `dokument`, `baustein`, `prosa`, `rumpf`, `verweis`, `anzahl`; meldet jedes Modul des Pakets von selbst an |
| `saku/web/routen/api/<bereich>.py` | die Routen eines Bereichs, eigener Blueprint `bp` |
| `saku/web/templates/api/_inhalt.html` | Rahmen der Inhalts-Dokumente: CSS der Web-Oberfläche, Formeln, Farbschema |
| `tests/test_api_<bereich>.py` | Tests je Bereich mit Demo-Daten |
| `tests/api_hilfe.py` | `beispiel(antwort, name)` legt Beispielantworten ab und prüft ihre Gestalt |
| `ios/SakuKern/` | Swift-Paket ohne Oberfläche: `Schnittstelle`, Modelle, `Ziel`; `swift test` läuft auf dem Mac |
| `ios/SakuKern/Tests/SakuKernTests/Beispiele/` | die Beispielantworten als JSON (nur Demo-Daten) |
| `ios/Saku/` | die App: `Sitzung`, `Wegweiser`, `Bereiche`, `Gemeinsam/`, je Bereich ein Ordner unter `Bereiche/` |
| `ios/Saku.xcodeproj` | Projekt mit synchronisierten Ordnern: neue Dateien gehören von selbst dazu |

**Vertrag zwischen Server und App:** `beispiel()` schreibt die echte Antwort des Testclients nach `Beispiele/<name>.json`.
pytest schlägt fehl, wenn die Antwort später andere Schlüssel oder Typen hat; `swift test` schlägt fehl, wenn das
Swift-Modell das Beispiel nicht lesen kann. Nach einer gewollten Änderung:

```bash
SAKU_BEISPIELE=schreiben ANTHROPIC_API_KEY= python -m pytest -q tests/test_api_*.py
swift test --package-path ios/SakuKern
```

## Bausteine der App

| Baustein | Wofür |
|---|---|
| `Sitzung` | `try await sitzung.hole("heute")`, `sitzung.sende("keiko/12/bewerten", ["ergebnis": 3])`; bei 401 erscheint die Anmeldung |
| `Laden { … } inhalt: { … }` | lädt beim Erscheinen, zeigt Fortschritt, Fehler mit „Noch einmal“ oder den Inhalt |
| `InhaltAnsicht(html:)` | zeigt ein `_html`-Dokument, so hoch wie sein Inhalt; Links auf Saku-Seiten öffnen den Bereich |
| `Wegweiser` | `wegweiser.oeffne("/rechnen/subnetz")`; der Bereich holt sein Ziel mit `wegweiser.abholen(.rechnen)` |
| `Ziel` | `ziel.rest`, `ziel.parameter["seed"]`, `ziel.abfrage` (alle Werte, auch `thema=3&thema=7`) |
| `AntwortEingabe(antwort:wert:marken:)`, `TeilaufgabeAnsicht` | Eingabe für alle Antwortarten und Kontext plus Aufgabe einer Teilaufgabe (`Bereiche/Ueben/Antwort/`), für Üben, Mini-Test und Simulation |
| `SakuKnopf(gefuellt:)`, `Statuspunkt`, `.karte()`, `.etikett()`, `Color.shu` … | Aussehen nach [DESIGN.md](DESIGN.md) |

## Endpunkte

| Route | Methode | Zweck |
|---|---|---|
| `/api/server` | GET | frei: Name, `api`-Version, ob ein Passwort nötig ist und ob die Sitzung gilt; angemeldet dazu `sensei`, `farbschema` |
| `/api/anmelden` | POST | `{"passwort": …}`; dieselbe Prüfung und Sperre wie die Anmeldeseite |
| `/api/abmelden` | POST | Sitzung beenden |

### Heute, Fahrplan, Einstellungen

| Route | Methode | Zweck |
|---|---|---|
| `/api/heute` | GET | alles für Heute: Gruß, Satz zum Tag, `weiter` und `knoepfe` als Web-Pfad, Termin, Tagesziel, Rechnen, Prüfungsreife, nächste Station, Lernserie, Themen, Lücken, Rückblick |
| `/api/heute/termin` | POST | `{"datum": "JJJJ-MM-TT"}` trägt den Termin des gewählten Prüfungsteils ein; Antwort ist Heute mit dem neuen Stand |
| `/api/fahrplan` | GET | `?tage=30` für die lange Prognose, sonst 14: Kennzahlen, Prognose je Tag, Tempo in Sätzen, Abdeckung, Gewinn je Thema, Meilensteine |
| `/api/einstellungen` | GET | Werte und Optionen: Beruf, Prüfungsteil, Termine, Puffer, Schwelle des Mini-Tests, Rechen-Tagesziel, Farbschema |
| `/api/einstellungen/<schluessel>` | POST | `{"wert": …}` mit denselben Prüfern wie `kern.FELDER` (auch `beruf` und `teil`); Antwort sind alle Einstellungen |

### Üben

| Route | Methode | Zweck |
|---|---|---|
| `/api/keiko/karte` | GET | nächste Karte oder Abschluss; Filter wie `/keiko/` (`thema` mehrfach, `muster`, `modus`, `extra`, `teilaufgabe`); liefert `zustand` |
| `/api/keiko/<id>/loesung` | GET, POST | `loesung_html`; mit `antwort` bei Freitext dazu der Stichpunkt-Abgleich (POST, weil lange Antworten in keine Adresse passen) |
| `/api/keiko/<id>/pruefen` | POST | `{"eingabe": …}` → Urteil, Marken je Option, Punkte; bei SQL Hinweise und `vergleich_html` |
| `/api/keiko/<id>/sql` | POST | SQL in der Sandbox ausführen → `ergebnis_html` |
| `/api/keiko/<id>/tabellen` | GET | Beispieldaten der Sandbox |
| `/api/keiko/<id>/bewerten` | POST | `{"zustand", "ergebnis": 1\|2\|3}` → nächste Karte oder Abschluss mit Rückmeldung |
| `/api/keiko/<id>/ueberspringen`, `/api/keiko/zurueck` | POST | nächste Karte; vorige Karte, ihre Bewertung ist zurückgenommen |
| `/api/keiko/<id>/markieren` | POST | markieren oder entmarkieren |

Für andere Bereiche: `from saku.web.routen.api.keiko import teilaufgabe, eingabe, marken` (JSON einer Teilaufgabe aus `karten.lade`,
Eingabe der App in der Gestalt von `antwort.eingabe`, Marken je Option).

### Rechnen

| Route | Methode | Zweck |
|---|---|---|
| `/api/rechnen` | GET | Übersicht: Gruppen mit Arten und Stand, fällige Arten, Tagesziel, Eckdaten des Sprints |
| `/api/rechnen/<art>` | GET | eine Aufgabe ohne Lösung (`?seed=`): `frage_html`, Felder, Tabelle, bei SQL und Pseudocode Beispieldaten und Merkblatt |
| `/api/rechnen/gemischt` | GET | die nächste Aufgabe von „Gemischt üben“ |
| `/api/rechnen/<art>/pruefen` | POST | prüft und speichert wie im Web: Urteil, je Feld richtig/Lösung/Denkfehler, `rechenweg_html` |
| `/api/rechnen/<art>/ausfuehren` | POST | SQL oder Pseudocode ausprobieren, zählt nicht |
| `/api/rechnen/sprint`, `/api/rechnen/sprint/neu` | GET | Eckdaten; neuer Sprint mit fünf Aufgaben |
| `/api/rechnen/sprint/abgeben` | POST | Punkte, Note und Rechenwege; doppelte Abgabe zählt einmal |
| `/api/rechnen/formeln` | GET | Formelsammlung: Gruppen mit Karten als `formeln_html` |
| `/api/rechnen/probe` | GET | Probeprüfung: Startseite mit Umfang, laufender Probeprüfung und Verlauf |
| `/api/rechnen/probe/neu` | POST | neue Probeprüfung oder die laufende; Antwort ist das Heft |
| `/api/rechnen/probe/<id>` | GET | Heft: Aufgaben mit gespeicherten Eingaben, `rest` in Sekunden; nach der Abgabe das Ergebnis |
| `/api/rechnen/probe/<id>/speichern`, `…/abgeben` | POST | Eingaben zwischenspeichern; speichern und einmal auswerten |

### Themen und Suche

| Route | Methode | Zweck |
|---|---|---|
| `/api/themen` | GET | Gliederung als Baum (Bereiche → Themen → Unterthemen) mit Wachstumsstufe, Lernstand, Gewicht; dazu die Lernfelder |
| `/api/themen/<id>` | GET | Notiz zum Thema: Kennzahlen, Lernstand, `beschreibung_html`, Unterthemen, Voraussetzungen, Begriffe, Teilaufgaben |
| `/api/begriffe/<id>`, `/api/lernfelder/<id>` | GET | Notiz zum Fachbegriff und zum Lernfeld |
| `/api/suche` | GET | `?q=`: Treffer in Gruppen (Themen, Fachbegriffe, Teilaufgaben, Befehle, Seiten), jeder mit `ziel` als Web-Pfad |

### Grundwissen und Verlauf

| Route | Methode | Zweck |
|---|---|---|
| `/api/keiko/grundwissen` | GET | nächste Begriffs-Karte oder Abschluss; `?modus=umgekehrt`: Definition und bis zu vier Begriffe zur Wahl; liefert `zustand` |
| `/api/keiko/grundwissen/<id>/bewerten` | POST | `{"zustand", "ergebnis": 1\|2\|3}` oder umgekehrt `{"zustand", "wahl": <id>}` → nächste Karte, nach einer Wahl mit Rückmeldung |
| `/api/keiko/verlauf` | GET | `?ergebnis=`, `?seite=`: Wochenrückblick, Filter, Bewertungen nach Tagen mit Verweis auf die Teilaufgabe |

### Lernpfad

| Route | Methode | Zweck |
|---|---|---|
| `/api/michi` | GET | der Pfad: Stationen mit Stand (`aktuell`, `gesperrt`, `leer`, `geschafft`), Wachstumsstufe, Fortschritt |
| `/api/michi/<station>` | GET | Station: `einfuehrung_html`, Themen, Verweise nach Üben und zum Rechentraining, Stand des Mini-Tests |
| `/api/michi/<station>/test` | GET | öffnet einen Mini-Test wie im Web; ein laufender kommt mit denselben Teilaufgaben wieder |
| `/api/michi/<station>/test/<id>/pruefen` | POST | anklickbare Antwort oder SQL prüfen, Punkte vorbelegen |
| `/api/michi/<station>/test` | POST | auswerten (nur einmal): bestanden, Punkte, Satz, wie es weitergeht |

### Prüfung

| Route | Methode | Zweck |
|---|---|---|
| `/api/shiken` | GET | Übersicht: Prüfungsbereiche und WiSo-Schnelltest, laufende Simulation, Hochrechnung, Verlauf |
| `/api/shiken/neu` | POST | `{"bereich": …}`: die laufende Simulation oder eine neue; Antwort ist der Stand |
| `/api/shiken/<id>` | GET | Stand: `simulation` (Heft mit `rest` in Sekunden, Aufgaben, gespeicherte Eingaben) oder `auswertung` |
| `/api/shiken/<id>/speichern` | POST | Antworten zwischenspeichern; `rest` stellt die Uhr nach |
| `/api/shiken/<id>/abgeben` | POST | abgeben, auch nach Ablauf; der Schnelltest ist danach ausgewertet |
| `/api/shiken/<id>/auswertung` | GET, POST | Punkte je Teilaufgabe (vorbelegt), Lösungshinweise, Note; POST wertet einmal aus |

### Sensei

| Route | Methode | Zweck |
|---|---|---|
| `/api/sensei` | GET | ob Sensei bereit ist (sonst ein Satz), das bisherige Gespräch; ruft keine KI |
| `/api/sensei/<modus>` | POST | `tipp`, `erklaeren`, `variante`, `pruefen`, `thema`, `chat`: legt die Anfrage an, liefert `anfrage` für den Strom; `pruefen` liefert gleich die Bewertung |
| `/api/sensei/stream/<anfrage>` | GET | Server-Sent Events, einmal abholbar: `delta` (bisheriger Text als Markdown), `fertig` (Antwort als `_html`-Dokument), `fehler` (ein Satz) |
| `/api/begriffe/<id>/erklaeren` | POST | Definition eines Fachbegriffs von Sensei, bleibt gespeichert |

Sensei kostet API-Guthaben: Die App ruft ihn nur auf, wenn jemand tippt, nie beim Laden und nie ein zweites Mal von selbst.
