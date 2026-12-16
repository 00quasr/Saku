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
        let gruppen: [Gruppe]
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
    struct Eingabe: Encodable, Equatable {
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

    /// Antwort auf die Abgabe: fertige Sätze, je Aufgabe die Felder und der Rechenweg (Reihenfolge wie im Sprint).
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
