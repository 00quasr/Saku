import Foundation

/// GET /api/einstellungen und die Antwort auf POST /api/einstellungen/<schluessel>: Werte und erlaubte Optionen.
/// Die Werte sind `var`: die Ansicht zeigt eine Änderung sofort und ersetzt sie durch die Antwort des Servers.
struct Einstellungen: Decodable, Equatable {
    struct Option: Decodable, Equatable, Identifiable {
        let wert: String
        let name: String
        var id: String { wert }
    }

    /// Termin eines Prüfungsteils; `info` sagt, was er bedeutet („Noch 60 Tage.“), `datum` als JJJJ-MM-TT.
    struct Termin: Decodable, Equatable, Identifiable {
        let schluessel: String
        let teil: String
        let gewaehlt: Bool
        let datum: String?
        let info: String
        let vorschlaege: [Terminvorschlag]
        var id: String { schluessel }
    }

    var beruf: String
    let berufe: [Option]
    var teil: String
    let teile: [Option]
    /// Der gewählte Prüfungsteil zuerst.
    let termine: [Termin]
    var pufferTage: Int
    var stationstestSchwelle: Double
    var rechnenZiel: Int
    var farbschema: String
    let farbschemas: [Option]
}
