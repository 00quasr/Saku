// Die Antwort einer Teilaufgabe als Daten für native Eingaben, gemeinsam für Üben, Simulation und Mini-Test.
// Benutzen: `@State var wert = AntwortWert(fuer: teilaufgabe.antwort)` anlegen und `AntwortEingabe(antwort: teilaufgabe.antwort,
// wert: $wert)` zeigen. `wert` geht unverändert als `eingabe` an den Server (z. B. POST keiko/<id>/pruefen); der wertet aus
// und schickt `[AntwortMarke]` zurück, die `AntwortEingabe(…, marken:)` an den Optionen zeigt.

import Foundation

/// Welche Eingabe eine Teilaufgabe verlangt; das entscheidet der Server (api/keiko.py: eingabefeld).
enum Antwortart: String, Decodable, Sendable {
    case frei, einfach, mehrfach, reihenfolge, zuordnung, zahl, code, sql, tabelle

    /// Eine Art, die diese Version der App noch nicht kennt, bleibt Freitext, statt die ganze Karte zu verwerfen.
    init(from decoder: Decoder) throws {
        self = Antwortart(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .frei
    }
}

/// Auswahlmöglichkeit oder Ziel einer Zuordnung: `wert` ist die Ziffer oder der Buchstabe davor.
struct AntwortOption: Decodable, Equatable, Identifiable, Sendable {
    let wert: String
    let text: String
    var id: String { wert }
}

struct Antwort: Decodable, Equatable, Sendable {
    let art: Antwortart
    let optionen: [AntwortOption]
    /// Nur bei Zuordnung: wohin die Optionen gehören können.
    let ziele: [AntwortOption]
    /// Bei Zahl, z. B. „€“; sonst leer.
    let einheit: String
    /// Bei Code das vorgegebene Gerüst; sonst leer.
    let vorlage: String
    /// Bei Tabelle die Kopfzeile und die Zeilen; leere Zellen sind auszufüllen.
    let zeilen: [[String]]
    /// SQL lässt sich auf Beispieldaten ausführen (POST keiko/<id>/sql, GET keiko/<id>/tabellen).
    let sandbox: Bool

    /// Die Tabelle mit dem, was in `text` (Markdown, siehe `markdown`) schon eingetragen ist; passt der Text nicht dazu, die leere.
    func tabelle(aus text: String) -> [[String]] {
        let gelesen = text.split(separator: "\n").map { zeile in
            zeile.split(separator: "|", omittingEmptySubsequences: false).dropFirst().dropLast().map { $0.trimmingCharacters(in: .whitespaces) }
        }
        return gelesen.map(\.count) == zeilen.map(\.count) ? gelesen : zeilen
    }

    /// Ausgefüllte Tabelle als Markdown, wie die Web-Oberfläche sie als Antwort speichert.
    static func markdown(_ zeilen: [[String]]) -> String {
        zeilen.map { "| " + $0.joined(separator: " | ") + " |" }.joined(separator: "\n")
    }
}

/// Was eingegeben wurde, kodiert, wie der Server es erwartet (api/keiko.py: eingabe).
struct AntwortWert: Encodable, Equatable, Sendable {
    /// Gewählte Optionen (einfach: höchstens eine).
    var wahl: [String] = []
    var zahl = ""
    /// Reihenfolge: Option → Platz („1“, „2“ …).
    var position: [String: String] = [:]
    /// Zuordnung: Option → Ziel.
    var ziel: [String: String] = [:]
    /// Freitext, Code, SQL oder die ausgefüllte Tabelle als Markdown.
    var text = ""

    init() {}

    /// Leere Eingabe; Code und SQL beginnen mit dem vorgegebenen Gerüst.
    init(fuer antwort: Antwort) {
        if antwort.art == .code || antwort.art == .sql { text = antwort.vorlage }
    }

    private enum Schluessel: String, CodingKey { case wahl, zahl, position, ziel, text }
    private struct Platz: Encodable { let wert, platz: String }
    private struct Zuordnung: Encodable { let wert, ziel: String }

    /// position und ziel als Paare: der Schreiber der Schnittstelle schriebe Schlüssel wie „A“ sonst klein.
    func encode(to encoder: Encoder) throws {
        var feld = encoder.container(keyedBy: Schluessel.self)
        try feld.encode(wahl, forKey: .wahl)
        try feld.encode(zahl, forKey: .zahl)
        try feld.encode(position.sorted { $0.key < $1.key }.map { Platz(wert: $0.key, platz: $0.value) }, forKey: .position)
        try feld.encode(ziel.sorted { $0.key < $1.key }.map { Zuordnung(wert: $0.key, ziel: $0.value) }, forKey: .ziel)
        try feld.encode(text, forKey: .text)
    }
}

/// Nach dem Prüfen je Option (bei Zahl heißt sie „zahl“): richtig, falsch oder nichts, und was dabeisteht („Platz 2“).
struct AntwortMarke: Decodable, Equatable, Sendable {
    let wert: String
    let richtig: Bool?
    let hinweis: String?
}
