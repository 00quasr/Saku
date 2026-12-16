import Foundation

/// GET keiko/verlauf: der Wochenrückblick (nur auf der ersten Seite) und alle Bewertungen nach Tagen, neueste zuerst.
struct Verlauf: Decodable, Equatable, Sendable {
    struct Filter: Decodable, Equatable, Sendable {
        /// 1, 2, 3 oder nil für alle.
        let ergebnis: Int?
        let titel: String
        let zeichen: String?
        let anzahl: Int
        let gewaehlt: Bool
    }

    struct Bewertung: Decodable, Equatable, Sendable {
        let uhrzeit: String
        let kennung: String
        let bereich: String
        let ergebnis: Int
        /// ✗, ~ oder ✓ zum Sehen, wort zum Vorlesen.
        let zeichen: String
        let wort: String
        /// „5 / 6“
        let punkte: String?
        let quelle: String
        /// Öffnet die Teilaufgabe in Üben; nil, wenn sie nicht mehr im Umfang ist.
        let pfad: String?
    }

    struct Tag: Decodable, Equatable, Sendable {
        /// JJJJ-MM-TT
        let datum: String
        let name: String
        /// Alle Bewertungen des Tages, auch mit Filter; zum Vorlesen mit Worten statt Zeichen.
        let summe: String
        let summeVorlesen: String
        var bewertungen: [Bewertung]
    }

    let rueckblick: Heute.Rueckblick?
    let filter: [Filter]
    var tage: [Tag]
    /// Satz, wenn es nichts zu zeigen gibt.
    let leer: String?
    var naechsteSeite: Int?

    /// Die nächste Seite anhängen; ein Tag, der über die Seitengrenze geht, bleibt ein Tag.
    mutating func anhaengen(_ seite: Verlauf) {
        var neue = seite.tage
        if let erster = neue.first, let letzter = tage.indices.last, tage[letzter].datum == erster.datum {
            tage[letzter].bewertungen += erster.bewertungen
            neue.removeFirst()
        }
        tage += neue
        naechsteSeite = seite.naechsteSeite
    }
}
