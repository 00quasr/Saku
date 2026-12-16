import SwiftUI

/// Ein Mini-Test im Gang: die Teilaufgaben, was dazu eingegeben und geprüft ist, am Ende das Ergebnis. Geprüft und
/// ausgewertet wird auf dem Server (docs/API.md); hier stehen die Aufrufe und der Stand der Eingaben.
@MainActor @Observable
final class LernpfadTestlauf {
    /// Was zu einer Teilaufgabe schon da ist.
    struct Blatt {
        var wert: AntwortWert
        /// Nach „Prüfen“ oder „Mit der Lösung vergleichen“; die Eingabe steht dann fest.
        var pruefung: LernpfadPruefung?
        /// Selbst vergeben oder vom Prüfen vorbelegt; nil: noch offen.
        var punkte: Double?
        var aufgedeckt = false
        /// Beispieldaten der SQL-Sandbox als Dokument.
        var tabellen: String?
    }

    /// Laufende Mini-Tests je Station. Sie überleben ihre Ansicht: auf dem iPhone verwirft „Mehr“ den Bereich, und der
    /// Server liefert einen laufenden Mini-Test nur mit seinen Teilaufgaben wieder, nicht mit den Eingaben.
    private static var laufend: [Int: LernpfadTestlauf] = [:]

    private let sitzung: Sitzung
    let test: LernpfadTest
    var blaetter: [Blatt]
    /// Welche Teilaufgabe zu sehen ist.
    private(set) var nr = 0
    private(set) var ergebnis: LernpfadErgebnis?
    private(set) var laeuft = false
    private(set) var meldung: String?

    /// Der Lauf zu dem Test, den der Server eben geliefert hat: der gemerkte, solange es dieselben Teilaufgaben sind.
    static func fuer(_ test: LernpfadTest, sitzung: Sitzung) -> LernpfadTestlauf {
        if let lauf = laufend[test.station.id], lauf.test.aufgaben.map(\.id) == test.aufgaben.map(\.id) { return lauf }
        let lauf = LernpfadTestlauf(test: test, sitzung: sitzung)
        laufend[test.station.id] = lauf
        return lauf
    }

    private init(test: LernpfadTest, sitzung: Sitzung) {
        self.test = test
        self.sitzung = sitzung
        blaetter = test.aufgaben.map { Blatt(wert: AntwortWert(fuer: $0.teilaufgabe.antwort)) }
    }

    var aufgabe: LernpfadTest.Aufgabe { test.aufgaben[nr] }
    var blatt: Blatt { blaetter[nr] }
    var letzte: Bool { nr == test.aufgaben.count - 1 }

    func zeige(_ nr: Int) {
        guard test.aufgaben.indices.contains(nr) else { return }
        self.nr = nr
        meldung = nil
    }

    func aufdecken() {
        blaetter[nr].aufgedeckt = true
    }

    /// Ein Aufruf zur Zeit; hat es nicht geklappt, steht der Satz in `meldung`.
    private func aufruf(_ arbeit: () async throws -> Void) async {
        guard !laeuft else { return }
        laeuft = true
        defer { laeuft = false }
        do {
            try await arbeit()
            meldung = nil
        } catch {
            if !abgebrochen(error) { meldung = fehlertext(error) }
        }
    }

    /// Eingabe prüfen oder mit der Lösung vergleichen. Prüft der Server, sind die Punkte danach vorbelegt und bleiben änderbar.
    func pruefen() async {
        let nr = nr, id = aufgabe.id
        await aufruf {
            let pruefung: LernpfadPruefung = try await sitzung.sende("michi/\(test.station.id)/test/\(id)/pruefen", ["eingabe": blaetter[nr].wert])
            blaetter[nr].pruefung = pruefung
            blaetter[nr].aufgedeckt = true
            if let punkte = pruefung.punkte { blaetter[nr].punkte = punkte }
        }
    }

    func tabellenZeigen() async {
        let nr = nr, id = aufgabe.id
        await aufruf { blaetter[nr].tabellen = try await (sitzung.hole("keiko/\(id)/tabellen") as UebenSqlErgebnis).ergebnisHtml }
    }

    /// Auswerten, einmal je Mini-Test. Wo man sich selbst bewertet, müssen vorher Punkte stehen (im Web ein Pflichtfeld);
    /// fehlen sie, geht es zu dieser Teilaufgabe statt zum Server.
    func auswerten() async {
        if let offen = test.aufgaben.indices.first(where: { !test.aufgaben[$0].serverPrueft && blaetter[$0].punkte == nil }) {
            zeige(offen)
            meldung = "Vergib dir bei dieser Teilaufgabe noch Punkte, dann wertet Saku aus."
            return
        }
        await aufruf {
            let antworten = zip(test.aufgaben, blaetter).map { LernpfadAbgabe.Eintrag(id: $0.id, eingabe: $1.wert, punkte: $1.punkte) }
            ergebnis = try await sitzung.sende("michi/\(test.station.id)/test", LernpfadAbgabe(antworten: antworten))
            Self.laufend[test.station.id] = nil
        }
    }
}
