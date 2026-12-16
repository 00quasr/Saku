import XCTest
@testable import SakuKern

final class ZielTests: XCTestCase {
    func testWebAdressenAlsZiel() {
        XCTAssertEqual(Ziel(pfad: "/keiko/?thema=12&modus=fehler")?.parameter, Ziel(pfad: "/keiko?modus=fehler&thema=12")?.parameter)
        let ueben = Ziel(pfad: "/keiko/?teilaufgabe=7")
        XCTAssertEqual(ueben?.reiter, .ueben)
        XCTAssertEqual(ueben?.rest, [])
        XCTAssertEqual(ueben?.parameter, ["teilaufgabe": "7"])
        XCTAssertEqual(Ziel(pfad: "/keiko/?thema=3&thema=7")?.abfrage.map(\.value), ["3", "7"])  // Üben reicht beide weiter
        XCTAssertEqual(Ziel(pfad: "/keiko/?thema=3&thema=7")?.parameter, ["thema": "3"])
        XCTAssertEqual(Ziel(pfad: "/rechnen/subnetz?seed=5")?.rest, ["subnetz"])
        XCTAssertEqual(Ziel(pfad: "/michi/3/test")?.rest, ["3", "test"])
        XCTAssertEqual(Ziel(pfad: "/keiko/grundwissen")?.rest, ["grundwissen"])
        XCTAssertEqual(Ziel(pfad: "/")?.reiter, .heute)
        XCTAssertEqual(Ziel(pfad: "/fahrplan")?.rest, ["fahrplan"])
        XCTAssertEqual(Ziel(pfad: "/niwa/?thema=16")?.reiter, .themen)
        XCTAssertNil(Ziel(pfad: "/bunseki/"))
        XCTAssertNil(Ziel(pfad: "/bild/aufgaben/x.png"))
    }

    func testNurLinksDesEigenenServers() {
        let server = URL(string: "https://saku.example.org")
        XCTAssertEqual(Ziel(url: URL(string: "https://saku.example.org/keiko/?teilaufgabe=7")!, server: server)?.parameter, ["teilaufgabe": "7"])
        XCTAssertNil(Ziel(url: URL(string: "https://example.com/keiko/")!, server: server))
    }
}
