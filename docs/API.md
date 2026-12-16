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
| Fehler | `{"fehler": "Ein ganzer Satz."}` mit Status 400, 401, 404 oder 429; die App zeigt den Satz |
| Anmeldung | Sitzungs-Cookie wie im Browser; ohne Sitzung antwortet `/api/…` mit 401 statt einer Weiterleitung |
| Datum | `JJJJ-MM-TT`, Zeitpunkte ISO 8601; Texte wie „in 3 Tagen“ zusätzlich fertig vom Server |
| Inhalt | Felder auf `_html`: ganzes Dokument (`api.dokument`, `api.baustein`, `api.prosa`) oder `null` |
| Verweise | Sprünge in andere Bereiche als Web-Pfad (`url_for`), z. B. `"/keiko/?thema=12"`; die App öffnet ihn mit `wegweiser.oeffne` |
| Status | Fahrschul-Status als `"neu"`, `"rot"`, `"gelb"`, `"gruen"` (`Statuspunkt`) |

## Aufbau

| Ort | Inhalt |
|---|---|
| `saku/web/routen/api/__init__.py` | Blueprint `/api`, Fehler als JSON, `dokument`, `baustein`, `prosa`; meldet jedes Modul des Pakets von selbst an |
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
| `Statuspunkt`, `.karte()`, `.etikett()`, `Color.shu` … | Aussehen nach [DESIGN.md](DESIGN.md) |

## Endpunkte

| Route | Methode | Zweck |
|---|---|---|
| `/api/server` | GET | frei: Name, `api`-Version, ob ein Passwort nötig ist und ob die Sitzung gilt; angemeldet dazu `sensei`, `farbschema` |
| `/api/anmelden` | POST | `{"passwort": …}`; dieselbe Prüfung und Sperre wie die Anmeldeseite |
| `/api/abmelden` | POST | Sitzung beenden |
