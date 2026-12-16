import Foundation

/// Modelle des Bereichs Prüfung (saku/web/routen/api/shiken.py). Zusammengestellt, gespeichert, ausgewertet und formuliert
/// wird auf dem Server; die App zeigt an und schickt Eingaben.
enum Pruefung {
    /// GET /api/shiken
    struct Uebersicht: Decodable, Equatable, Sendable {
        struct Laufend: Decodable, Equatable, Sendable {
            let id: Int
            /// „Eine Simulation läuft noch: …“
            let hinweis: String
            /// Warum sich gerade keine neue starten lässt.
            let gesperrt: String
        }

        /// Prüfungsbereich oder der WiSo-Schnelltest.
        struct Bereich: Decodable, Hashable, Identifiable, Sendable {
            /// Geht unverändert an shiken/neu.
            let bereich: String
            /// „Prüfungsbereich“ oder „Schnelltest“.
            let etikett: String
            let name: String
            /// „90 Minuten · 4 Aufgaben · aus 3 Prüfungen“
            let eckdaten: String
            let hinweis: String?
            var id: String { bereich }
        }

        struct Hochrechnung: Decodable, Equatable, Sendable {
            struct Zeile: Decodable, Equatable, Identifiable, Sendable {
                /// Schlüssel für die eigenen Punkte: POST einstellungen/<einstellung>.
                let einstellung: String
                let name: String
                /// „20 %“
                let gewicht: String
                /// 0 bis 100, eigene Angabe oder Schätzung; nil: fehlt noch.
                let punkte: Int?
                let eigenePunkte: Int?
                /// Woher die Punkte kommen: „deine Angabe“, „letzte Simulation“, „fehlt noch“.
                let quelle: String
                let note: Int?
                var id: String { einstellung }
            }

            struct Regel: Decodable, Equatable, Sendable {
                let text: String
                /// nil: noch offen.
                let erfuellt: Bool?
            }

            let erklaerung: String
            /// Gesamtpunkte; nil, solange ein Bereich fehlt.
            let punkte: Int?
            /// „Punkte · Note 3“
            let note: String?
            let bestanden: Bool?
            /// „bestanden“, „nicht bestanden“, „noch offen“
            let urteil: String
            let zeilen: [Zeile]
            let regeln: [Regel]
            /// Je möglicher mündlicher Ergänzungsprüfung ein Satz.
            let ergaenzungen: [String]
        }

        /// Eine Simulation im Verlauf.
        struct Lauf: Decodable, Equatable, Identifiable, Sendable {
            let id: Int
            /// „16.12.2026“
            let datum: String
            let bereich: String
            /// laeuft, offen (abgegeben, noch nicht ausgewertet) oder fertig.
            let stand: String
            /// Auf 100 umgerechnet, nur wenn fertig.
            let punkte: Int?
            /// „3 · befriedigend“
            let note: String?
            let bestanden: Bool?
            /// „Bestanden“, „Noch nicht“, „Auswertung offen“, „Läuft“
            let ergebnis: String
        }

        /// Der Satz, wenn noch keine Prüfungen im Katalog sind; dann gibt es nichts zu starten.
        let leer: String?
        /// „Viel Erfolg. …“; die App setzt 頑張って davor.
        let motto: String
        let erklaerung: String
        let laufend: Laufend?
        let bereiche: [Bereich]
        let hochrechnung: Hochrechnung
        let verlauf: [Lauf]
        let verlaufLeer: String
    }

    /// Rumpf für shiken/neu.
    struct Start: Encodable, Sendable {
        let bereich: String
    }

    /// GET shiken/<id> und die Antwort auf neu, abgeben und auswertung: läuft die Simulation, das Heft, sonst die Auswertung.
    struct Stand: Decodable, Equatable, Sendable {
        let id: Int
        let bereich: String
        let simulation: Heft?
        let auswertung: Auswertung?
    }

    /// Was zu einer Teilaufgabe schon gespeichert ist, in der Gestalt, in der `AntwortWert` es schickt.
    struct Eingabe: Decodable, Equatable, Sendable {
        struct Platz: Decodable, Equatable, Sendable {
            let wert: String
            let platz: String
        }

        struct Zuordnung: Decodable, Equatable, Sendable {
            let wert: String
            let ziel: String
        }

        let wahl: [String]
        let zahl: String
        let position: [Platz]
        let ziel: [Zuordnung]
        /// Code und SQL beginnen mit der Vorlage.
        let text: String

        var wert: AntwortWert {
            var wert = AntwortWert()
            (wert.wahl, wert.zahl, wert.text) = (wahl, zahl, text)
            wert.position = Dictionary(position.map { ($0.wert, $0.platz) }, uniquingKeysWith: { $1 })
            wert.ziel = Dictionary(ziel.map { ($0.wert, $0.ziel) }, uniquingKeysWith: { $1 })
            return wert
        }
    }

    /// Die laufende Simulation als Aufgabenheft.
    struct Heft: Decodable, Equatable, Sendable {
        struct Aufgabe: Decodable, Equatable, Sendable {
            /// „1. Aufgabe (18 Punkte)“
            let titel: String
            /// Zeitplan: „≈ 22 min“
            let zeit: String
            /// „aus Sommer 2023, Aufgabe 1“
            let herkunft: String
            /// Ausgangssituation und Einleitung, einmal für alle Teilaufgaben.
            let kontextHtml: String?
            let teilaufgaben: [Teil]
        }

        struct Teil: Decodable, Equatable, Identifiable, Sendable {
            let teilaufgabe: Teilaufgabe
            /// „a)“
            let kennung: String
            let eingabe: Eingabe
            var id: Int { teilaufgabe.id }
        }

        let dauerMin: Int
        /// Sekunden bis zum Ende nach der Uhr des Servers, gemessen bei dieser Antwort.
        let rest: Int
        /// „4 Aufgaben · 90 Minuten Prüfungszeit · 72 Punkte“
        let daten: String
        let hinweise: [String]
        let aufgaben: [Aufgabe]

        var teile: [Teil] { aufgaben.flatMap(\.teilaufgaben) }
    }

    /// Rumpf für shiken/<id>/speichern und shiken/<id>/abgeben.
    struct Antworten: Encodable, Sendable {
        struct Eintrag: Encodable, Sendable {
            let teilaufgabeId: Int
            let eingabe: AntwortWert
        }

        let antworten: [Eintrag]

        init(_ werte: [Int: AntwortWert]) {
            antworten = werte.sorted { $0.key < $1.key }.map { Eintrag(teilaufgabeId: $0.key, eingabe: $0.value) }
        }
    }

    /// Antwort auf shiken/<id>/speichern.
    struct Gespeichert: Decodable, Equatable, Sendable {
        /// „Gespeichert um 12:03“
        let meldung: String
        /// Stellt die Uhr nach; 0: die Zeit ist um.
        let rest: Int
    }

    /// Abgegebene Simulation: erst Punkte vergeben (Anklickbares und SQL sind vorbelegt), danach Note und Stempel.
    struct Auswertung: Decodable, Equatable, Sendable {
        struct Ergebnis: Decodable, Equatable, Sendable {
            let bestanden: Bool
            /// „Bestanden mit 74 Punkten, befriedigend.“ oder „Noch nicht. Die meisten Punkte kosteten: …“; davor steht 合格 oder 再.
            let satz: String
            /// „54 von 72 Punkten · umgerechnet 75 von 100 · Note 3 · befriedigend“
            let punkte: String
            let hinweis: String
            /// Nicht bestanden: Web-Pfad in den Fehlerkorb für den Wegweiser.
            let fehlerkorb: String?
        }

        /// Was Saku selbst geprüft hat: „automatisch bewertet: 1 Zeile fehlt.“; fehler: die SQL-Anweisung lief nicht.
        struct Auto: Decodable, Equatable, Sendable {
            let text: String
            let fehler: Bool
        }

        struct Zeile: Decodable, Equatable, Identifiable, Sendable {
            let teilaufgabe: Teilaufgabe
            let eingabe: Eingabe
            /// Anklickbare Antwort: je Option richtig oder falsch, für `AntwortEingabe(…, marken:)`.
            let marken: [AntwortMarke]?
            /// Jede andere Antwort als Text; nil: keine Antwort.
            let eigene: String?
            let loesungHtml: String?
            /// „von 8“
            let von: String
            /// Nach dem Auswerten: „4 von 8“.
            let erreicht: String?
            /// Nach dem Auswerten: „automatisch bewertet“ oder „selbst bewertet, automatisch wären es 4“.
            let bewertet: String?
            /// Vor dem Auswerten: Punkte, die Saku vorschlägt („4“, „2,5“).
            let vorbelegt: String?
            let auto: Auto?
            /// Freitext: Stichpunkt-Abgleich mit der Musterlösung, zum Aufklappen.
            let stichpunkteHtml: String?
            var id: Int { teilaufgabe.id }
        }

        let fertig: Bool
        let ergebnis: Ergebnis?
        /// Nur vor dem Auswerten.
        let erklaerung: String?
        let teilaufgaben: [Zeile]
    }

    /// Rumpf für shiken/<id>/auswertung: Punkte als Text, wie eingetippt („2,5“); der Server liest und begrenzt sie.
    struct Punkte: Encodable, Sendable {
        struct Eintrag: Encodable, Sendable {
            let teilaufgabeId: Int
            let punkte: String
        }

        let punkte: [Eintrag]

        init(_ werte: [Int: String]) {
            punkte = werte.sorted { $0.key < $1.key }.map { Eintrag(teilaufgabeId: $0.key, punkte: $0.value) }
        }
    }
}
