import Foundation

/// GET /api/themen: die Gliederung im Umfang (Bereiche → Themen → Unterthemen) und die Lernfelder.
struct ThemenGliederung: Decodable, Equatable {
    let bereiche: [ThemaKnoten]
    let lernfelder: [NotizVerweis]
}

/// Ein Thema der Gliederung. Wachstumsstufe, Lernstand und Gewicht kommen fertig formuliert vom Server.
struct ThemaKnoten: Decodable, Equatable, Identifiable {
    let id: Int
    let name: String
    /// "bereich", "thema" oder "unterthema"
    let art: String
    /// "samen", "keim", "knospe" oder "bluete", dazu das Zeichen (種) und das deutsche Wort (Samen)
    let stufe: String
    let stufeZeichen: String
    let stufeWort: String
    /// „25 % sicher“
    let lernstand: String
    /// „32 Punkte · 33,3 % aller Punkte“
    let gewicht: String
    /// Seit dem letzten Besuch eine Stufe aufgestiegen: Der Garten blüht, einmal.
    let aufgeblueht: Bool
    let kinder: [ThemaKnoten]
}

/// Verweis auf eine andere Notiz: Thema, Begriff oder Lernfeld, je nach Liste, in der er steht.
struct NotizVerweis: Decodable, Equatable, Identifiable {
    let id: Int
    let name: String
    let untertitel: String?
}

/// Teilaufgabe, in der ein Thema oder Begriff drankam; `ziel` öffnet sie im Üben.
struct Fundstelle: Decodable, Equatable, Identifiable {
    let teilaufgabeId: Int
    let titel: String
    let status: String
    let punkte: String
    let auszug: String
    let ziel: String

    var id: Int { teilaufgabeId }
}

/// Ein Stück des Lernstand-Balkens: Anteil (0 bis 1) der Punkte mit diesem Status.
struct ThemaLernstandTeil: Decodable, Equatable {
    let status: String
    let anteil: Double
    let text: String
}

/// Sprung in einen anderen Bereich, `ziel` als Web-Pfad.
struct NotizSprung: Decodable, Equatable {
    let titel: String
    let ziel: String
}

/// GET /api/themen/<id>: die Notiz zu einem Thema.
struct ThemaNotiz: Decodable, Equatable {
    let id: Int
    let name: String
    let art: String
    let stufe: String
    let stufeZeichen: String
    let stufeWort: String
    let kennzahlen: String
    let lernstand: [ThemaLernstandTeil]
    /// Web-Pfad zum Üben dieses Themas: "/keiko/?thema=16"
    let ueben: String
    /// Rechenart, die zum Thema passt.
    let rechnen: NotizSprung?
    /// Die Wissensseite als Dokument für die InhaltAnsicht.
    let beschreibungHtml: String?
    let lernfelder: [NotizVerweis]
    let unterthemen: [ThemaKnoten]
    let voraussetzungen: [NotizVerweis]
    /// Themen, die auf diesem aufbauen.
    let folgen: [NotizVerweis]
    let begriffe: [NotizVerweis]
    let teilaufgaben: [Fundstelle]
}

/// GET /api/begriffe/<id>: die Notiz zu einem Fachbegriff.
struct BegriffNotiz: Decodable, Equatable {
    let id: Int
    let name: String
    let kennzahlen: String
    /// Erklärung von Sensei, wenn es sie schon gibt.
    let erklaerungHtml: String?
    let themen: [NotizVerweis]
    /// Begriffe, die oft mit diesem zusammen drankommen.
    let verwandt: [NotizVerweis]
    let fundstellen: [Fundstelle]
}

/// GET /api/lernfelder/<id>: die Notiz zu einem Lernfeld.
struct LernfeldNotiz: Decodable, Equatable {
    let id: Int
    let name: String
    /// „Lernfeld 5 · 2. Ausbildungsjahr“
    let etikett: String
    let kennzahlen: String
    let themen: [NotizVerweis]
}

/// Eine Notiz im Bereich Themen, geschrieben wie in der Web-Oberfläche: /niwa/?thema=16, ?begriff=3, ?lernfeld=5.
enum Notiz: Hashable, Sendable {
    case thema(Int), begriff(Int), lernfeld(Int)

    init?(ziel: Ziel) {
        guard ziel.reiter == .themen else { return nil }
        func nummer(_ name: String) -> Int? { ziel.parameter[name].flatMap { Int($0) } }
        if let id = nummer("thema") {
            self = .thema(id)
        } else if let id = nummer("begriff") {
            self = .begriff(id)
        } else if let id = nummer("lernfeld") {
            self = .lernfeld(id)
        } else {
            return nil
        }
    }

    init?(pfad: String) {
        guard let ziel = Ziel(pfad: pfad) else { return nil }
        self.init(ziel: ziel)
    }

    /// Pfad der Notiz in der Schnittstelle, für `sitzung.hole`.
    var adresse: String {
        switch self {
        case .thema(let id): "themen/\(id)"
        case .begriff(let id): "begriffe/\(id)"
        case .lernfeld(let id): "lernfelder/\(id)"
        }
    }
}
