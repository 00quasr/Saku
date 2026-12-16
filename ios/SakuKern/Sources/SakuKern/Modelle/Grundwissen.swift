import Foundation

/// GET keiko/grundwissen und die Antwort auf keiko/grundwissen/<id>/bewerten: die nächste Begriffs-Karte oder der Abschluss.
struct Grundwissen: Decodable, Equatable, Sendable {
    /// Was in dieser Runde schon dran war. Die App ändert es nicht, sie schickt es mit jedem Bewerten zurück.
    struct Zustand: Codable, Equatable, Sendable {
        let runde: [Int]
    }

    /// Nach einer Wahl: „Richtig: Join.“, „Gesucht war Join, nicht Normalform.“
    struct Rueckmeldung: Decodable, Equatable, Sendable {
        let richtig: Bool
        let text: String
    }

    struct Option: Decodable, Equatable, Identifiable, Sendable {
        let id: Int
        let name: String
    }

    struct Karte: Decodable, Equatable, Sendable {
        let id: Int
        let status: String
        /// Umgekehrt nil: Der Name ist die Antwort.
        let name: String?
        /// „3× in deinen Prüfungen“
        let haeufigkeit: String?
        /// Die Definition, umgekehrt ohne den gesuchten Namen.
        let definitionHtml: String?
        let fundstellen: UebenVerweis?
        /// Umgekehrt: „Welcher Begriff ist gemeint?“ und die Begriffe zur Wahl; sind es zu wenige, sagt hinweis, warum.
        let frage: String?
        let optionen: [Option]
        let hinweis: String?
    }

    struct Abschluss: Decodable, Equatable, Sendable {
        let titel: String
        let text: String?
        /// Wie es weitergeht; der erste Verweis ist der naheliegende.
        let weiter: [UebenVerweis]
    }

    let zustand: Zustand
    /// Richtung: die Definition lesen und unter Begriffen wählen.
    let umgekehrt: Bool
    /// „Grundwissen · 3 fällig · 12 neu“
    let etikett: String
    let rueckmeldung: Rueckmeldung?
    let karte: Karte?
    let abschluss: Abschluss?
}

/// Rumpf für keiko/grundwissen/<id>/bewerten: ergebnis (1, 2, 3) nach dem Aufdecken oder wahl, der gewählte Begriff.
struct GrundwissenSchritt: Encodable, Equatable, Sendable {
    let zustand: Grundwissen.Zustand
    var ergebnis: Int?
    var wahl: Int?
}
