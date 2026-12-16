import Foundation

/// GET /api/suche?q=: Treffer wie in der Befehlspalette der Web-Oberfläche, in Gruppen und in der Reihenfolge des Servers.
struct Suchergebnis: Decodable, Equatable {
    let q: String
    let gruppen: [Suchgruppe]
    /// Ein Satz, wenn nichts gefunden wurde.
    let hinweis: String?
}

struct Suchgruppe: Decodable, Equatable, Identifiable {
    let titel: String
    let treffer: [Suchtreffer]

    var id: String { titel }
}

struct Suchtreffer: Decodable, Equatable, Identifiable {
    /// "thema", "begriff", "teilaufgabe", "befehl" oder "seite"
    let art: String
    let titel: String
    let untertitel: String?
    /// Web-Pfad, den `Ziel` kennt: "/keiko/?teilaufgabe=7", "/niwa/?thema=16"
    let ziel: String
    /// Fahrschul-Status, nur bei Teilaufgaben.
    let status: String?

    var id: String { "\(art) \(ziel) \(titel)" }
}
