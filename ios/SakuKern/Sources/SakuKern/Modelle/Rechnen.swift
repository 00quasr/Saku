import Foundation

/// Modelle des Bereichs Rechnen (saku/web/routen/api/rechnen.py). Gerechnet und geprüft wird auf dem Server.
enum Rechnen {
    /// GET /api/rechnen
    struct Uebersicht: Decodable, Equatable {
        struct Heute: Decodable, Equatable {
            let gerechnet: Int
            let richtig: Int
            /// Rechenaufgaben am Tag; 0 heißt: kein Tagesziel.
            let ziel: Int
        }

        struct Gruppe: Decodable, Equatable, Identifiable {
            let name: String
            let arten: [Art]
            var id: String { name }
        }

        struct Art: Decodable, Equatable, Identifiable {
            let art: String
            let titel: String
            let beschreibung: String
            let faellig: Bool
            /// Die letzten Ergebnisse, älteste zuerst, 1 = richtig.
            let letzte: [Int]
            /// Fertiger Satz: „3 von 5 zuletzt · 12 gerechnet“.
            let stand: String
            var id: String { art }
        }

        let heute: Heute
        /// So viele Arten sind fällig; „Gemischt üben“ nimmt sie zuerst.
        let faellig: Int
        let sprint: SprintEckdaten
        let probe: ProbeEckdaten
        let gruppen: [Gruppe]
    }

    struct ProbeEckdaten: Decodable, Equatable {
        let anzahl: Int
        let minuten: Int
    }

    /// GET /api/rechnen/<art>?seed= und /api/rechnen/gemischt, auch die Aufgaben eines Sprints. Ohne Lösung.
    struct Aufgabe: Decodable, Equatable {
        struct Feld: Decodable, Equatable, Identifiable {
            let name: String
            let label: String
            /// zahl, text, ip, ipv6, liste, datum, pfad, binaer, hex, wochentage, verhaeltnis, sql, code
            let typ: String
            let einheit: String
            /// Auswahl statt Eingabe, wenn nicht leer.
            let optionen: [String]
            let platzhalter: String?
            var id: String { name }
        }

        /// Zelle der Eingabetabelle: Text oder der Name eines Felds.
        struct Zelle: Decodable, Equatable {
            let text: String?
            let feld: String?
        }

        struct Tabelle: Decodable, Equatable {
            let kopf: [String]
            let zeilen: [[Zelle]]
        }

        let art: String
        let seed: Int
        let gruppe: String
        let artTitel: String
        let titel: String
        let frageHtml: String?
        let felder: [Feld]
        let tabelle: Tabelle?
        /// SQL oder Pseudocode lässt sich vor dem Prüfen ausprobieren.
        let ausfuehren: Bool
        let beispieldatenHtml: String?
        let merkblattHtml: String?
        /// Zeitpunkt des Servers; geht beim Prüfen zurück, daraus wird die Dauer.
        let start: Int

        /// Die Eingaben in der Reihenfolge der Felder, wie die Schnittstelle sie erwartet.
        func eingaben(_ werte: [String: String]) -> [Eingabe] {
            felder.map { Eingabe(name: $0.name, wert: werte[$0.name] ?? "") }
        }
    }

    /// Als Liste, nicht als Objekt: der Kodierer schriebe Feldnamen als Schlüssel um (Feld „A“ → „a“).
    struct Eingabe: Codable, Equatable {
        let name: String
        let wert: String
    }

    /// Rumpf für POST /api/rechnen/<art>/pruefen; `aufgeben` zeigt den Rechenweg und zählt als nicht gelöst.
    struct Versuch: Encodable {
        let seed: Int
        let start: Int
        let eingaben: [Eingabe]
        let aufgeben: Bool
    }

    /// Antwort auf das Prüfen.
    struct Ergebnis: Decodable, Equatable {
        struct Verweis: Decodable, Equatable {
            let text: String
            /// Web-Pfad für den Wegweiser, z. B. `/keiko/?thema=12`.
            let ziel: String
        }

        /// 3 richtig, 2 teilweise, 1 falsch, 0 aufgegeben.
        let stufe: Int
        let urteil: String
        let hinweis: String?
        let felder: [Feldergebnis]
        /// SQL und Pseudocode: was abweicht, Testfälle.
        let auswertungHtml: String?
        let rechenwegHtml: String?
        let formelnHtml: String?
        let inPruefungen: Verweis?
    }

    struct Feldergebnis: Decodable, Equatable {
        let name: String
        let richtig: Bool
        /// Die richtige Lösung, wenn das Feld falsch ist (SQL und Pseudocode stehen im Rechenweg).
        let loesung: String?
        let denkfehler: String?
    }

    /// Rumpf und Antwort für POST /api/rechnen/<art>/ausfuehren.
    struct Lauf: Encodable {
        let seed: Int
        let eingabe: String
    }

    struct Laufergebnis: Decodable, Equatable {
        let ergebnisHtml: String?
    }

    /// GET /api/rechnen/sprint
    struct SprintEckdaten: Decodable, Equatable {
        let anzahl: Int
        let minuten: Int
        /// Punkte je Aufgabe.
        let punkte: Int
    }

    /// GET /api/rechnen/sprint/neu
    struct Sprint: Decodable, Equatable {
        let anzahl: Int
        let minuten: Int
        let punkte: Int
        let start: Int
        let aufgaben: [Aufgabe]

        /// Rumpf der Abgabe: Arten, Seeds und Start gehören zum Zustand, den die App wieder mitschickt.
        func abgabe(_ werte: [[String: String]]) -> Abgabe {
            Abgabe(aufgaben: aufgaben.map { .init(art: $0.art, seed: $0.seed) }, start: start,
                   eingaben: zip(aufgaben, werte).map { aufgabe, eingaben in aufgabe.eingaben(eingaben) })
        }
    }

    /// Rumpf für POST /api/rechnen/sprint/abgeben.
    struct Abgabe: Encodable {
        struct Aufgabe: Encodable {
            let art: String
            let seed: Int
        }

        let aufgaben: [Aufgabe]
        let start: Int
        let eingaben: [[Eingabe]]
    }

    /// Antwort auf die Abgabe: fertige Sätze, je Aufgabe die Felder und der Rechenweg (Reihenfolge wie im Sprint). In
    /// derselben Gestalt kommt das Ergebnis einer Probeprüfung.
    struct Sprintergebnis: Decodable, Equatable {
        struct Aufgabe: Decodable, Equatable {
            let punkteText: String
            let felder: [Feldergebnis]
            /// Nicht die vollen Punkte: der Rechenweg steht gleich offen da.
            let rechenwegOffen: Bool
            let rechenwegHtml: String?
        }

        let punkteText: String
        let noteText: String
        let bestanden: Bool
        let hinweis: String
        let aufgaben: [Aufgabe]
    }

    /// GET /api/rechnen/probe: Startseite der Probeprüfung.
    struct Probestart: Decodable, Equatable {
        struct Eintrag: Decodable, Equatable, Identifiable {
            let id: Int
            let datum: String
            /// Lernpfad beim Anlegen, z. B. „AP1“.
            let umfang: String
            /// Nur nach der Abgabe: „62,5“ und „3 · befriedigend“.
            let punkteText: String?
            let noteText: String?
            /// nil: nicht abgegeben (läuft noch oder die Zeit ist um).
            let bestanden: Bool?
            /// In Worten: „Bestanden“, „Noch nicht“, „Läuft“ …
            let ergebnis: String
        }

        let ueberschrift: String
        /// Der Umfang einer neuen Probeprüfung in Worten.
        let umfang: String
        /// Titel des Knopfs: starten oder zur laufenden.
        let knopf: String
        /// Nummer der laufenden Probeprüfung.
        let laufend: Int?
        let verlauf: [Eintrag]
    }

    /// Das Heft einer Probeprüfung: POST /api/rechnen/probe/neu, GET /api/rechnen/probe/<id> und die Antwort auf die Abgabe.
    /// Die Prüfung liegt auf dem Server; die App schickt nur die Eingaben.
    struct Probe: Decodable, Equatable {
        struct Aufgabe: Decodable, Equatable {
            /// „3. Aufgabe (8 Punkte)“
            let titel: String
            /// Zeitplan: „≈ 7 min“
            let zeit: String
            let herkunft: String
            let punkteText: String
            let aufgabe: Rechnen.Aufgabe
            /// Was schon gespeichert ist.
            let eingaben: [Eingabe]
        }

        let id: Int
        let umfang: String
        let daten: String
        let zeitplan: String
        let minuten: Int
        /// Sekunden bis zur automatischen Abgabe; 0: die Zeit ist um.
        let rest: Int
        let aufgaben: [Aufgabe]
        /// Erst nach der Abgabe.
        let ergebnis: Sprintergebnis?

        /// Die gespeicherten Eingaben je Aufgabe nach Feldname, für die Felder der App.
        var eingaben: [[String: String]] {
            aufgaben.map { Dictionary($0.eingaben.map { ($0.name, $0.wert) }, uniquingKeysWith: { erste, _ in erste }) }
        }

        /// Rumpf für Zwischenspeichern und Abgabe.
        func abgabe(_ werte: [[String: String]]) -> Probeabgabe {
            Probeabgabe(eingaben: zip(aufgaben, werte).map { aufgabe, eingaben in aufgabe.aufgabe.eingaben(eingaben) })
        }
    }

    /// Rumpf für POST /api/rechnen/probe/<id>/speichern und …/abgeben: je Aufgabe die Eingaben, in der Reihenfolge des Hefts.
    struct Probeabgabe: Encodable, Equatable {
        let eingaben: [[Eingabe]]
    }

    /// Antwort auf das Zwischenspeichern: „Gespeichert um 12:34“ oder „Schon abgegeben“.
    struct Gespeichert: Decodable, Equatable {
        let text: String
    }

    /// GET /api/rechnen/formeln
    struct Formelsammlung: Decodable, Equatable {
        struct Gruppe: Decodable, Equatable, Identifiable {
            let name: String
            let karten: [Karte]
            var id: String { name }
        }

        struct Karte: Decodable, Hashable, Identifiable {
            let art: String
            let titel: String
            /// Quelltext der Karte, nur für die Suche.
            let text: String
            let formelnHtml: String?
            var id: String { art }
        }

        let gruppen: [Gruppe]

        /// Gruppen mit den Karten, deren Titel oder Text das Wort enthält; leere Gruppen fallen weg.
        func gefiltert(_ suche: String) -> [Gruppe] {
            let wort = suche.trimmingCharacters(in: .whitespaces)
            guard !wort.isEmpty else { return gruppen }
            return gruppen.compactMap { gruppe in
                let karten = gruppe.karten.filter { $0.titel.localizedCaseInsensitiveContains(wort) || $0.text.localizedCaseInsensitiveContains(wort) }
                return karten.isEmpty ? nil : Gruppe(name: gruppe.name, karten: karten)
            }
        }
    }
}

/// Was im Bereich Rechnen auf der Übersicht liegen kann.
enum RechnenSeite: Hashable {
    /// Ohne Art: „Gemischt üben“, der Server wählt. Ohne Seed: eine neue Aufgabe. gemischt: die erste Aufgabe steht fest,
    /// danach geht es gemischt weiter.
    case aufgabe(art: String?, seed: Int?, gemischt: Bool = false)
    case sprint
    /// Mit Nummer gleich dieses Heft, sonst die Startseite der Probeprüfung.
    case probe(id: Int?)
    case formeln
    case formel(Rechnen.Formelsammlung.Karte)

    /// Wohin ein Ziel im Bereich führt: `/rechnen/subnetz?seed=5&gemischt=1`, `/rechnen/gemischt`, `/rechnen/formeln`,
    /// `/rechnen/sprint`, `/rechnen/probe`, `/rechnen/probe/12`. Ohne Seite (nil) die Übersicht.
    init?(ziel: Ziel) {
        switch ziel.rest.first {
        case nil: return nil
        case "probe": self = .probe(id: ziel.rest.dropFirst().first.flatMap { Int($0) })
        case "formeln": self = .formeln
        case "sprint": self = .sprint
        case "gemischt": self = .aufgabe(art: nil, seed: nil)
        case let art?:
            self = .aufgabe(art: art, seed: ziel.parameter["seed"].flatMap { Int($0) }, gemischt: ziel.parameter["gemischt"] == "1")
        }
    }
}
