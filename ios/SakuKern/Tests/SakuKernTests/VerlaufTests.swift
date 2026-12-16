import XCTest
@testable import SakuKern

final class VerlaufTests: XCTestCase {
    func testVerlaufNachTagen() throws {
        let verlauf: Verlauf = try beispiel("verlauf")
        XCTAssertEqual(verlauf.tage.map(\.name), ["Heute", "Gestern"])
        XCTAssertEqual(verlauf.tage[0].summe, "2 Bewertungen · 2 Teilaufgaben · ✓ 1 · ~ 1 · ✗ 0")
        XCTAssertEqual(verlauf.tage[0].summeVorlesen, "2 Bewertungen · 2 Teilaufgaben · gewusst 1 · teilweise 1 · nicht gewusst 0")
        XCTAssertEqual(verlauf.filter.map(\.zeichen), [nil, "✗", "~", "✓"])
        XCTAssertEqual(verlauf.filter.map(\.gewaehlt), [true, false, false, false])
        let bewertung = verlauf.tage[0].bewertungen[1]
        XCTAssertEqual(bewertung.kennung, "Sommer 2023 · Aufgabe 1 a")
        XCTAssertEqual(bewertung.punkte, "5 / 6")
        XCTAssertEqual(bewertung.wort, "gewusst")
        XCTAssertEqual(bewertung.pfad.flatMap { Ziel(pfad: $0) }?.parameter, ["teilaufgabe": "1"])
        XCTAssertEqual(verlauf.rueckblick?.zahlen.first?.zusatz, "↑ Vorwoche 0")
        XCTAssertNil(verlauf.leer)
        XCTAssertNil(verlauf.naechsteSeite)
    }

    func testLeer() throws {
        let verlauf: Verlauf = try beispiel("verlauf-leer")
        XCTAssertEqual(verlauf.leer, "Noch keine Bewertung. Was du übst, steht hier Tag für Tag.")
        XCTAssertTrue(verlauf.tage.isEmpty && verlauf.filter.isEmpty)
        XCTAssertNil(verlauf.rueckblick)
    }

    /// Geht ein Tag über die Seitengrenze, bleibt er ein Tag.
    func testNaechsteSeiteAnhaengen() throws {
        let ganz: Verlauf = try beispiel("verlauf")
        var verlauf = ganz
        verlauf.tage = [ganz.tage[0]]
        verlauf.naechsteSeite = 1
        verlauf.anhaengen(ganz)
        XCTAssertEqual(verlauf.tage.map(\.name), ["Heute", "Gestern"])
        XCTAssertEqual(verlauf.tage[0].bewertungen.count, 4)
        XCTAssertEqual(verlauf.tage[1], ganz.tage[1])
        XCTAssertNil(verlauf.naechsteSeite)
    }
}
