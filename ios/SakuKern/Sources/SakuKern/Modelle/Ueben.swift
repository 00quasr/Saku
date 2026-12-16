import Foundation

/// Stand einer Runde: Filter, was schon dran war und seit wann die Karte offen ist. Die App liest ihn nicht aus, sie
/// schickt ihn mit jedem Aufruf unverändert zurück (in der Web-Oberfläche sind das die versteckten Formularfelder).
struct UebenZustand: Codable, Equatable, Sendable {
    let modus: String?
    let themen: [Int]
    let muster: Int?
    let runde: [Int]
    let extra: Bool
    let start: Int?
}

/// Sprung in einen Bereich: `wegweiser.oeffne(pfad)`.
struct UebenVerweis: Decodable, Equatable, Sendable {
    let titel: String
    let pfad: String
}

/// IHK-Operator der Aufgabe („Nennen“) und was er verlangt.
struct UebenOperator: Decodable, Equatable, Sendable {
    let name: String
    let erklaerung: String
}

struct UebenKarte: Decodable, Equatable, Sendable {
    let teilaufgabe: Teilaufgabe
    let markiert: Bool
    let themaPfad: [String]
    /// „Fehlerkorb · zuletzt ✗ heute · noch 2× „Gewusst“ bis sicher“; zum Vorlesen mit Worten statt Zeichen.
    let stand: String
    let standVorlesen: String
    /// Warum die Karte jetzt dran ist: „neu aus dem Tagesziel“.
    let warum: String?
    /// Variante nach einem Fehler: „Ähnlich wie eben …“.
    let hinweis: String?
    let operatoren: [UebenOperator]
    /// Wiederkehrendes Muster, der Verweis übt alle davon.
    let muster: UebenVerweis?
    let rechenart: UebenVerweis?
    let aehnlich: [UebenVerweis]
}

struct UebenAbschluss: Decodable, Equatable, Sendable {
    /// tagesziel, runde oder leer.
    let art: String
    let titel: String
    let text: String?
    /// Wie es weitergeht; der erste Verweis ist der naheliegende.
    let weiter: [UebenVerweis]
    let sicherHeute: [UebenVerweis]
    let lernserie: Int
    let lernserieText: String
}

/// GET keiko/karte und die Antwort auf Bewerten, Überspringen und Zurück: die nächste Karte oder der Abschluss.
struct UebenRunde: Decodable, Equatable, Sendable {
    let zustand: UebenZustand
    let rundenname: String
    let erledigt: Int
    let gesamt: Int
    /// Nach dem Bewerten: „Sicher. Das sitzt.“, „… wieder dran morgen“.
    let rueckmeldung: String?
    let karte: UebenKarte?
    let abschluss: UebenAbschluss?
}

/// Rumpf für keiko/<id>/bewerten (mit ergebnis), keiko/<id>/ueberspringen und keiko/zurueck.
struct UebenSchritt: Encodable, Equatable, Sendable {
    let zustand: UebenZustand
    var ergebnis: Int?
    /// Nur, wenn der Vorschlag nach dem Prüfen übernommen wird.
    var punkte: Double?
    var antwort: String?
}

/// keiko/<id>/loesung: Lösungshinweis und bei Freitext der Abgleich mit den Stichpunkten der Musterlösung.
struct UebenLoesung: Decodable, Equatable, Sendable {
    struct Abgleich: Decodable, Equatable, Sendable {
        struct Teil: Decodable, Equatable, Sendable {
            let text: String
            /// Das Wort steht in der eigenen Antwort.
            let treffer: Bool
        }
        struct Punkt: Decodable, Equatable, Sendable {
            let erkannt: Bool
            let teile: [Teil]
        }
        let titel: String
        let punkte: [Punkt]
        /// 1, 2 oder 3: der Knopf, den der Abgleich nahelegt.
        let vorschlag: Int
        let vorschlagText: String
        let hinweis: String
    }
    let loesungHtml: String?
    let abgleich: Abgleich?
}

/// POST keiko/<id>/pruefen: Urteil des Servers und sein Vorschlag für die Bewertung.
struct UebenPruefung: Decodable, Equatable, Sendable {
    let ergebnis: Int
    let urteil: String
    /// punkte und zusammenfassung gehen beim Bewerten mit.
    let punkte: Double
    let punkteText: String?
    let zusammenfassung: String
    /// Anklickbare Eingaben: je Option richtig oder falsch; bei SQL nil.
    let marken: [AntwortMarke]?
    /// SQL: was vom erwarteten Ergebnis abweicht.
    let hinweise: [String]
    let vergleichHtml: String?
    let loesungHtml: String?
}

/// POST keiko/<id>/sql und GET keiko/<id>/tabellen.
struct UebenSqlErgebnis: Decodable, Equatable, Sendable {
    let ergebnisHtml: String?
}

/// POST keiko/<id>/markieren.
struct UebenMarkiert: Decodable, Equatable, Sendable {
    let markiert: Bool
}
