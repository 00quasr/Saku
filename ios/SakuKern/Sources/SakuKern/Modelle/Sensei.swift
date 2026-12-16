import Foundation

/// GET /api/sensei: ob Sensei antworten kann und das Gespräch der App.
struct SenseiStand: Decodable, Equatable, Sendable {
    let bereit: Bool
    /// Warum nicht: Sensei ist aus (kein Schlüssel) oder während einer Simulation pausiert.
    let hinweis: String?
    /// Für das leere Gespräch und das Eingabefeld.
    let einleitung: String
    let platzhalter: String
    /// Kennung des Gesprächs: Die App merkt sie sich und schickt sie mit jeder Frage und beim nächsten Laden mit.
    let gespraech: String
    let nachrichten: [SenseiNachricht]
}

struct SenseiNachricht: Decodable, Equatable, Sendable {
    let vonSensei: Bool
    /// Die Frage; bei Sensei die Antwort, wie er sie geschrieben hat (Markdown).
    let text: String
    /// Die Antwort von Sensei als Dokument, dasselbe wie am Ende des Stroms.
    let antwortHtml: String?
}

/// Rumpf für POST /api/sensei/<modus>: tipp, erklaeren, variante und pruefen (dort mit antwort) zu einer Teilaufgabe,
/// thema zu einem Thema, chat mit frage und gespraech. Was nicht gesetzt ist, geht nicht mit.
struct SenseiFrage: Encodable, Equatable, Sendable {
    var teilaufgabe: Int?
    var thema: Int?
    var antwort: String?
    var frage: String?
    var gespraech: String?
}

/// Antwort auf POST /api/sensei/<modus>: die Kennung für den Strom (sensei/stream/<anfrage>) oder bei pruefen gleich die Bewertung.
struct SenseiAnfrage: Decodable, Equatable, Sendable {
    let anfrage: String?
    /// „Tipp“, „Erklären“, „Antwort prüfen“: steht im Etikett hinter 先生 Sensei.
    let titel: String
    /// „KI-Übung, keine IHK-Aufgabe“ bei der Variante.
    let kennzeichen: String?
    /// Die Teilaufgabe hat keinen offiziellen Lösungshinweis.
    let hinweis: String?
    let bewertung: SenseiBewertung?
}

/// Was Sensei von der eigenen Antwort hält. Ein Vorschlag: Er zählt erst, wenn er übernommen wird (`SenseiUebernahme`).
struct SenseiBewertung: Decodable, Equatable, Sendable {
    let punkte: Double
    /// „5 von 6 Punkten“
    let punkteText: String
    /// „Note 2 · gut (geschätzt)“
    let note: String
    let richtig: [String]
    let fehlt: [String]
    /// Ein Satz, wie die Antwort vollständig wird.
    let hinweis: String
    /// 1, 2 oder 3: nicht gewusst, teilweise, gewusst.
    let vorschlag: Int
    let vorschlagText: String
}

/// Rumpf für POST keiko/<id>/bewerten, wenn der Vorschlag von Sensei übernommen wird: Im Verlauf steht dann, dass er von ihm kommt.
struct SenseiUebernahme: Encodable, Equatable, Sendable {
    let zustand: UebenZustand
    let ergebnis: Int
    let punkte: Double
    let antwort: String
    let quelle = "sensei"
}

/// POST /api/begriffe/<id>/erklaeren: die Erklärung zum Fachbegriff, wie sie danach auch in der Notiz steht.
struct SenseiErklaerung: Decodable, Equatable, Sendable {
    let erklaerungHtml: String?
}

/// Was der Strom einer Antwort meldet (GET /api/sensei/stream/<anfrage>).
enum SenseiEreignis: Equatable, Sendable {
    /// Der bisherige Text der Antwort als Markdown.
    case delta(String)
    /// Die ganze Antwort als Dokument für die InhaltAnsicht.
    case fertig(String)
    /// Statt einer Antwort der Satz, warum es keine gibt (abgelaufen, Sensei nicht erreichbar).
    case fehler(String)

    /// Ereignisse, die diese Version der App nicht kennt, fallen weg.
    init?(_ ereignis: StromEreignis) {
        switch ereignis.name {
        case "delta": self = .delta(ereignis.daten)
        case "fertig": self = .fertig(ereignis.daten)
        case "fehler": self = .fehler(ereignis.daten)
        default: return nil
        }
    }
}
