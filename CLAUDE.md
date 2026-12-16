# Saku – Hinweise für Agenten

Lokaler Trainer für die IHK-Abschlussprüfung Fachinformatiker (Flask, SQLite, htmx). Überblick: `README.md`,
Aufbau und Routen: `docs/ARCHITEKTUR.md`, iOS-App und JSON-Schnittstelle: `docs/API.md`, Oberfläche: `docs/DESIGN.md`, Sensei und Kosten: `docs/SENSEI.md`.

## Befehle

```bash
ANTHROPIC_API_KEY= GROQ_API_KEY= python -m pytest -q                 # alle Tests, Demo-Daten, keine KI
python -m tests.demo_daten /tmp/saku-demo               # erfundene Demo-Datenbank
ANTHROPIC_API_KEY= GROQ_API_KEY= SAKU_DATENORDNER=/tmp/saku-demo SAKU_PORT=5071 python -m saku start --browser
```

Frischer Worktree: `saku/web/static/vendor/` und `saku/web/static/fonts/*.woff2` fehlen (gitignored). Aus einem
vorhandenen Checkout kopieren oder `python -m saku assets` (lädt aus dem Netz).

## iOS-App

Native Oberfläche in `ios/` (SwiftUI, ab iOS 18), spricht JSON unter `/api`: Grundsätze, Aufbau und Endpunkte in `docs/API.md`.

```bash
swift test --package-path ios/SakuKern                  # Modelle und Schnittstelle, auf dem Mac, ohne Simulator
xcodebuild -project ios/Saku.xcodeproj -scheme Saku -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath ios/.xcode -jobs 4 build CODE_SIGNING_ALLOWED=NO
```

- Neue Swift-Dateien in den passenden Ordner legen, sie gehören von selbst zum Projekt; `project.pbxproj` nicht anfassen.
- Keine Lernlogik in Swift: der Server rechnet und formuliert, die App zeigt an. Reicher Inhalt als `_html`-Dokument.
- Jede Antwort der Schnittstelle hat ein Beispiel (`beispiel()` in `tests/api_hilfe.py`) und einen Swift-Test, der es liest.

## Regeln

- **Keine KI-Aufrufe.** Nie `claude -p`, nie die Claude- oder Groq-API, kein `python -m saku analyse` mit KI-Schritten. Tests,
  Testserver und Skripte immer mit leerem `ANTHROPIC_API_KEY` und leerem `GROQ_API_KEY`; `saku/config.py` lädt sonst `.env` mit echten Schlüsseln.
- **Urheberrecht.** Keine echten Prüfungstexte ins Repo, auch nicht in Tests, Kommentare oder Commit-Texte. Tests
  nutzen nur erfundene Aufgaben (`tests/demo_daten.py`). `data/` ist privat und bleibt ignoriert.
- **Lernstand geht nie verloren.** Bewertungen, FSRS-Daten, Stationstests und Einstellungen überstehen jeden
  Pipeline-Lauf, jede Migration und jeden Import.
- **Migrationen** in `saku/db.py` (`MIGRATIONEN`): nur neue, höhere Nummern; nie eine kleinere nach einer größeren
  (liefe auf migrierten Datenbanken nie). `db/schema.sql` setzt `user_version` auf die höchste Nummer.
- **Testserver** nie auf Port 5050 (läuft beim Nutzer), immer mit Demo-Daten. Nicht 5061: den Port sperren Browser.
- **Git:** auf dem eigenen Branch committen; kein Push, kein Merge, kein Deploy.
- **Stil:** wie der Code drumherum, deutsche Namen und Kommentare, knapp. Oberflächentexte auf Deutsch in ganzen Sätzen.
- **Fehler beheben:** erst ein Test, der den Fehler zeigt, dann die Korrektur an der gemeinsamen Stelle.
