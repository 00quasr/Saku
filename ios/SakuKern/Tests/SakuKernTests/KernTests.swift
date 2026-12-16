import XCTest
@testable import SakuKern

final class KernTests: XCTestCase {
    func testServerStand() throws {
        let stand: ServerStand = try beispiel("server")
        XCTAssertEqual(stand.name, "Saku")
        XCTAssertEqual(stand.farbschema, "dunkel")
        XCTAssertEqual(stand.sensei, false)
    }

    func testFehlerSatzDesServers() {
        let antwort = Data(#"{"fehler": "Das Passwort stimmt nicht."}"#.utf8)
        XCTAssertThrowsError(try Schnittstelle.lies(antwort, status: 401) as ServerStand) { fehler in
            XCTAssertEqual(fehler as? SakuFehler, SakuFehler(status: 401, meldung: "Das Passwort stimmt nicht."))
        }
        XCTAssertThrowsError(try Schnittstelle.lies(Data("<html>".utf8), status: 502) as ServerStand) { fehler in
            XCTAssertEqual((fehler as? SakuFehler)?.status, 502)
        }
    }

    func testAdresseMitParametern() {
        let api = Schnittstelle(server: URL(string: "https://saku.example.org")!)
        XCTAssertEqual(api.adresse("keiko/karte", ["thema": "3", "modus": nil]).absoluteString, "https://saku.example.org/api/keiko/karte?thema=3")
        XCTAssertEqual(api.adresse("heute").absoluteString, "https://saku.example.org/api/heute")
        let themen = [URLQueryItem(name: "thema", value: "3"), URLQueryItem(name: "thema", value: "7")]
        XCTAssertEqual(api.adresse("keiko/karte", abfrage: themen).absoluteString, "https://saku.example.org/api/keiko/karte?thema=3&thema=7")
    }

    func testServerAdresseAusDerEingabe() {
        XCTAssertEqual(Schnittstelle.serverAdresse(" saku.example.org/ ")?.absoluteString, "https://saku.example.org")
        XCTAssertEqual(Schnittstelle.serverAdresse("127.0.0.1:5071")?.absoluteString, "http://127.0.0.1:5071")
        XCTAssertEqual(Schnittstelle.serverAdresse("localhost:5050")?.absoluteString, "http://localhost:5050")
        XCTAssertEqual(Schnittstelle.serverAdresse("mac.local:5050")?.absoluteString, "http://mac.local:5050")
        XCTAssertEqual(Schnittstelle.serverAdresse("http://saku.example.org")?.absoluteString, "http://saku.example.org")
        XCTAssertNil(Schnittstelle.serverAdresse(""))
        XCTAssertNil(Schnittstelle.serverAdresse("ftp://saku.example.org"))
    }
}
