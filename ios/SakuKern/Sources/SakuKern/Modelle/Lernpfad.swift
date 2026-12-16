import Foundation

/// Eine Station des Lernpfads. Stand, Wachstumsstufe und Fortschritt kommen fertig formuliert vom Server.
struct LernpfadStation: Decodable, Equatable, Identifiable, Sendable {
    let id: Int
    let position: Int
    let titel: String
    /// „Station 3 von 7“
    let ort: String
    /// "aktuell", "gesperrt", "leer" (ohne Teilaufgaben, zählt als geschafft) oder "geschafft"
    let stand: String
    /// Der Stand als Wort: „du bist hier“, „gesperrt“, „ohne Teilaufgaben“, „geschafft“
    let standText: String
    /// „2 von 5 sicher“
    let fortschritt: String
    /// "samen", "keim", "knospe" oder "bluete", dazu das Zeichen (種) und das deutsche Wort (Samen)
    let stufe: String
    let stufeZeichen: String
    let stufeWort: String

    var aktuell: Bool { stand == "aktuell" }
    var gesperrt: Bool { stand == "gesperrt" }
}

/// GET /api/michi: der Lernpfad.
struct Lernpfad: Decodable, Equatable, Sendable {
    /// „Station 4 von 7“ oder „Alle 7 Stationen geschafft“
    let stand: String?
    /// Ohne Stationen: warum es noch keinen Pfad gibt.
    let leer: String?
    let stationen: [LernpfadStation]
}

/// Knopf mit Ziel als Web-Pfad: im Lernpfad selbst (`LernpfadOrt.weg`) oder in einem anderen Bereich (`wegweiser.oeffne`).
struct LernpfadVerweis: Decodable, Equatable, Sendable {
    let titel: String
    let pfad: String
}

/// GET /api/michi/<station>: die Station mit Einführung, Sprüngen in andere Bereiche und dem Stand ihres Mini-Tests.
struct LernpfadStationInhalt: Decodable, Equatable, Sendable {
    struct Thema: Decodable, Equatable, Identifiable, Sendable {
        let id: Int
        let name: String
        /// Die Notiz im Bereich Themen: "/niwa/?thema=16"
        let ziel: String
    }

    struct Rechenart: Decodable, Equatable, Sendable {
        let titel: String
        /// „4 von 5 zuletzt richtig“ oder „noch nicht gerechnet“
        let stand: String
        let ziel: String
    }

    struct MiniTest: Decodable, Equatable, Sendable {
        /// Wie viele Teilaufgaben und ab wann die Station geschafft ist.
        let text: String
        /// „Zuletzt: 16 von 18 Punkten · bestanden“
        let zuletzt: String?
        /// Dass jeder Mini-Test nur einmal ausgewertet wird.
        let hinweis: String
        /// Die Station ist nicht gesperrt.
        let offen: Bool
        /// Einer ist geöffnet und noch nicht ausgewertet: Er kommt mit denselben Teilaufgaben wieder.
        let laeuft: Bool
    }

    let station: LernpfadStation
    let gesperrtHinweis: String?
    let einfuehrungHtml: String?
    let themen: [Thema]
    /// Web-Pfad zum Üben der Station: "/keiko/?thema=3&thema=7"; nil ohne Teilaufgaben.
    let ueben: String?
    let rechentraining: [Rechenart]
    let miniTest: MiniTest
}

/// GET /api/michi/<station>/test: der Mini-Test. Der Aufruf öffnet einen oder liefert den laufenden noch einmal.
struct LernpfadTest: Decodable, Equatable, Sendable {
    struct Aufgabe: Decodable, Equatable, Identifiable, Sendable {
        let teilaufgabe: Teilaufgabe
        /// Wie sie zu Punkten kommt: "pruefen" (der Server wertet aus), "vergleichen" (Freitext mit Stichpunkt-Abgleich)
        /// oder "selbst" (Lösung aufdecken und selbst bewerten).
        let art: String
        let hinweis: String?
        /// Zum Aufdecken; bei "pruefen" kommt die Lösung erst mit `LernpfadPruefung`.
        let loesungHtml: String?

        var id: Int { teilaufgabe.id }
        var serverPrueft: Bool { art == "pruefen" }
    }

    let station: LernpfadStation
    let anleitung: String
    /// Ohne Teilaufgaben mit Punkten: warum es keinen Mini-Test gibt.
    let leer: String?
    let aufgaben: [Aufgabe]
}

/// POST michi/<station>/test/<id>/pruefen: vorbelegte Punkte (bei Freitext keine), Marken je Option, Lösung, Abgleich.
struct LernpfadPruefung: Decodable, Equatable, Sendable {
    let punkte: Double?
    /// Die SQL-Anweisung läuft nicht: 0 Punkte vorbelegt, `hinweis` nennt die Meldung.
    let fehler: Bool
    /// „automatisch bewertet: 1 Zeile fehlt.“
    let hinweis: String?
    let marken: [AntwortMarke]?
    let loesungHtml: String?
    /// Freitext: welche Stichpunkte der Musterlösung in der eigenen Antwort stehen.
    let abgleichHtml: String?
}

/// Rumpf für POST michi/<station>/test: je Teilaufgabe die Eingabe und die Punkte; ohne Punkte wertet der Server selbst aus.
struct LernpfadAbgabe: Encodable, Equatable, Sendable {
    struct Eintrag: Encodable, Equatable, Sendable {
        let id: Int
        let eingabe: AntwortWert
        let punkte: Double?
    }

    let antworten: [Eintrag]
}

/// Antwort auf POST michi/<station>/test: wie es ausging und wie es weitergeht, der erste Verweis ist der naheliegende.
struct LernpfadErgebnis: Decodable, Equatable, Sendable {
    let bestanden: Bool
    /// „Station geschafft.“ oder „Noch nicht.“
    let titel: String
    /// „16 von 18 Punkten · 89 %“
    let punkte: String
    /// „nötig: 80 %“
    let noetig: String
    let text: String
    let weiter: [LernpfadVerweis]
}

/// Ein Ort im Lernpfad unter dem Pfad selbst, geschrieben wie in der Web-Oberfläche: /michi/3, /michi/3/test.
enum LernpfadOrt: Hashable, Sendable {
    case station(Int)
    case test(Int)

    /// Der Stapel zu einem Ziel: /michi/ → leer (der Pfad), /michi/3 → die Station, /michi/3/test → die Station und ihr Mini-Test.
    static func weg(_ ziel: Ziel) -> [LernpfadOrt] {
        guard ziel.reiter == .lernpfad, let id = ziel.rest.first.flatMap({ Int($0) }) else { return [] }
        return ziel.rest.dropFirst().first == "test" ? [.station(id), .test(id)] : [.station(id)]
    }
}
