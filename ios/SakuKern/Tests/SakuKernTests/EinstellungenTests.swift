import XCTest
@testable import SakuKern

final class EinstellungenTests: XCTestCase {
    func testEinstellungen() throws {
        let stand: Einstellungen = try beispiel("einstellungen")
        XCTAssertEqual(stand.beruf, "1201")
        XCTAssertEqual(stand.berufe.map(\.name), ["Anwendungsentwicklung", "Systemintegration"])
        XCTAssertEqual(stand.termine.map(\.schluessel), ["pruefungstermin", "pruefungstermin_ap1"])
        XCTAssertEqual(stand.termine[0].gewaehlt, true)
        XCTAssertNotNil(stand.termine[0].datum.flatMap(Tagesdatum.datum))
        XCTAssertNil(stand.termine[1].datum)
        XCTAssertEqual(stand.pufferTage, 7)
        XCTAssertEqual(stand.stationstestSchwelle, 0.8)
        XCTAssertEqual(stand.rechnenZiel, 5)
        XCTAssertEqual(stand.farbschemas.map(\.wert), ["system", "hell", "dunkel"])
    }
}
