import Foundation

/// GET /api/heute und die Antwort auf POST /api/heute/termin: alles, was der Bereich Heute zeigt. Sätze kommen fertig vom Server.
struct Heute: Decodable, Equatable {
    /// Sprung in einen anderen Bereich; `pfad` ist die Adresse der Web-Oberfläche für `wegweiser.oeffne`.
    struct Knopf: Decodable, Equatable {
        let titel: String
        let pfad: String
    }

    /// `tage` fehlt ohne Termin (dann gibt es `vorschlaege`), negativ liegt er zurück; `text` sagt es jeweils in Worten.
    struct Termin: Decodable, Equatable {
        let tage: Int?
        let text: String
        let datum: String?
        let vorschlaege: [Terminvorschlag]
    }

    struct Tagesziel: Decodable, Equatable {
        let ziel: Int
        let erledigt: Int
        let neu: Int
        let wiederholungen: Int
        let neuOffen: Int
        let wdhOffen: Int
        let fehlerkorb: Int
        let minuten: Int
        let erreicht: Bool
    }

    /// Das kleine Tagesziel für Rechnen; `ziel` 0 heißt ausgeschaltet.
    struct Rechnen: Decodable, Equatable {
        let text: String
        let gerechnet: Int
        let ziel: Int
        let pfad: String
    }

    struct Reife: Decodable, Equatable {
        let prozent: Double
        let mankai: Bool
        let satz: String
        let gruen: Int
        let gelb: Int
        let rot: Int
        let neu: Int
    }

    /// `steine`: die Stationen um die aktuelle als "fertig", "aktuell" oder "offen".
    struct Station: Decodable, Equatable {
        let position: Int
        let anzahl: Int
        let titel: String
        let text: String
        let pfad: String
        let steine: [String]
    }

    struct Lernserie: Decodable, Equatable {
        struct Tag: Decodable, Equatable {
            let buchstabe: String
            let uebungen: Int
            let text: String
        }

        let tage: Int
        let text: String
        let woche: [Tag]
    }

    /// Prüfungspunkte eines Themas nach Lernstand; der Rest bis `punkte` ist noch neu.
    struct Thema: Decodable, Equatable {
        let name: String
        let punkte: Double
        let gruen: Double
        let gelb: Double
        let rot: Double
        let pfad: String
    }

    struct Luecke: Decodable, Equatable {
        let `operator`: String
        let thema: String
        let anzahl: Int
        let beispiel: String
        let pfad: String
    }

    struct Rueckblick: Decodable, Equatable {
        struct Zahl: Decodable, Equatable {
            let zahl: String
            let text: String
            let zusatz: String?
        }

        struct Thema: Decodable, Equatable {
            let name: String
            let text: String
            let pfad: String
        }

        let zahlen: [Zahl]
        let staerkstes: Thema?
        let schwaechstes: Thema?
    }

    /// Noch keine Teilaufgaben auf dem Server: die Zahlen sind dann 0, die Listen leer.
    let leer: Bool
    let gruss: String
    let grussJapanisch: String
    let datum: String
    let satz: String
    let weiter: Knopf
    let knoepfe: [Knopf]
    let termin: Termin
    let ziel: Tagesziel
    let rechnen: Rechnen?
    let reife: Reife
    let station: Station?
    let lernserie: Lernserie
    let themen: [Thema]
    let luecken: [Luecke]
    let rueckblick: Rueckblick?
    /// Adresse einer noch laufenden Simulation.
    let simulation: String?
}

/// Offizieller IHK-Termin als Vorschlag für den Prüfungstermin (Heute und Einstellungen).
struct Terminvorschlag: Decodable, Equatable, Identifiable {
    let datum: String
    let name: String
    let anzeige: String
    var id: String { datum }
}

/// GET /api/fahrplan: Prognose der nächsten Tage, Tempo, Abdeckung nach Prüfungsgewicht, was am meisten bringt, Meilensteine.
struct Fahrplan: Decodable, Equatable {
    struct Kennzahl: Decodable, Equatable {
        let etikett: String
        let zahl: String
        let text: String
    }

    struct Tag: Decodable, Equatable, Identifiable {
        let tag: String
        let buchstabe: String
        let nummer: Int
        let wdh: Int
        let neu: Int
        let heute: Bool
        let pruefung: Bool
        let text: String
        var id: String { tag }
    }

    struct Tempo: Decodable, Equatable {
        let titel: String
        let satz: String?
        let klein: String
        let hinweis: String?
    }

    /// Anteile der Prüfungspunkte in Prozent, zusammen 100.
    struct Thema: Decodable, Equatable {
        let name: String
        let sicher: Double
        let aufbau: Double
        let nie: Double
        let text: String
        let pfad: String
    }

    struct Bereich: Decodable, Equatable {
        let name: String
        let sicher: Double
        let aufbau: Double
        let nie: Double
        let text: String
        let themen: [Thema]
    }

    struct Abdeckung: Decodable, Equatable {
        let satz: String
        let sicher: Double
        let aufbau: Double
        let nie: Double
        let bereiche: [Bereich]
    }

    struct Gewinn: Decodable, Equatable {
        let name: String
        let text: String
        let punkte: String
        let pfad: String
    }

    struct Meilenstein: Decodable, Equatable, Identifiable {
        let uid: String
        let datum: String
        let titel: String
        let text: String
        var id: String { uid }
    }

    /// Auf dem Server gibt es noch keine Teilaufgaben: wie auf Heute nur der Hinweis, wie es losgeht.
    let leer: Bool
    let titel: String
    /// Leer ohne kommenden Termin; dann sagt `hinweis`, warum.
    let kennzahlen: [Kennzahl]
    let hinweis: String?
    let spanne: Int
    let prognose: [Tag]
    let tempo: Tempo
    let abdeckung: Abdeckung
    let gewinn: [Gewinn]
    let meilensteine: [Meilenstein]
}

/// Tage reisen als `JJJJ-MM-TT` (docs/API.md); für die Datumswahl als `Date` in der Zeitzone des Geräts.
enum Tagesdatum {
    private static let format = Date.ISO8601FormatStyle(timeZone: .current).year().month().day()

    static func datum(_ text: String) -> Date? { try? format.parse(text) }
    static func text(_ datum: Date) -> String { datum.formatted(format) }
}
