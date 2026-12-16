import XCTest
@testable import SakuKern

/// Antwortet anstelle des Netzes mit festem Status und Rumpf.
private final class StromAttrappe: URLProtocol {
    static var antwort = (status: 200, rumpf: "")

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        let kopf = HTTPURLResponse(url: request.url!, statusCode: Self.antwort.status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: kopf, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(Self.antwort.rumpf.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}

/// Leser und Strom bekommen feste Eingaben, kein Netz: die Zeilen, wie der Server sie schreibt (tests/test_api_sensei.py).
final class StromTests: XCTestCase {
    func testStromDerSchnittstelleOhneNetz() async throws {
        let einstellung = URLSessionConfiguration.ephemeral
        einstellung.protocolClasses = [StromAttrappe.self]
        let api = Schnittstelle(server: URL(string: "http://saku.test")!, sitzung: URLSession(configuration: einstellung))

        StromAttrappe.antwort = (200, "event: delta\ndata: Denk an \n\nevent: fertig\ndata: <!doctype html>\ndata: <p>Denk an Puffer</p>\n\n")
        var ereignisse: [SenseiEreignis] = []
        for try await ereignis in api.strom("sensei/stream/abc") {
            ereignisse.append(try XCTUnwrap(SenseiEreignis(ereignis)))
        }
        XCTAssertEqual(ereignisse, [.delta("Denk an "), .fertig("<!doctype html>\n<p>Denk an Puffer</p>")])

        // ein Fehler-Status kommt als Satz des Servers, wie bei jedem anderen Aufruf
        StromAttrappe.antwort = (401, #"{"fehler": "Nicht angemeldet."}"#)
        do {
            for try await _ in api.strom("sensei/stream/abc") {}
            XCTFail("Der Strom hätte den Fehler werfen müssen.")
        } catch {
            XCTAssertEqual(error as? SakuFehler, SakuFehler(status: 401, meldung: "Nicht angemeldet."))
        }
    }

    private func lies(_ text: String) -> [StromEreignis] {
        var leser = StromLeser()
        return Array(text.utf8).compactMap { leser.lies($0) }
    }

    func testEreignisseMitMehrzeiligenDaten() {
        let text = "event: delta\ndata: Erste Zeile mit <b>HTML</b>\ndata: \ndata: Siehe [T1].\n\nevent: fertig\ndata: <!doctype html>\ndata: <p>Ende</p>\n\n"
        XCTAssertEqual(lies(text), [StromEreignis(name: "delta", daten: "Erste Zeile mit <b>HTML</b>\n\nSiehe [T1]."),
                                    StromEreignis(name: "fertig", daten: "<!doctype html>\n<p>Ende</p>")])
        XCTAssertEqual(lies(text).compactMap(SenseiEreignis.init), [.delta("Erste Zeile mit <b>HTML</b>\n\nSiehe [T1]."), .fertig("<!doctype html>\n<p>Ende</p>")])
    }

    func testEreignisKommtErstMitSeinerLeerzeile() {
        var leser = StromLeser()
        XCTAssertEqual(Array("event: delta\ndata: Größe · 先生\n".utf8).compactMap { leser.lies($0) }, [])
        // Umlaute und Kanji sind mehrere Bytes und kommen trotzdem ganz an
        XCTAssertEqual(leser.lies(UInt8(ascii: "\n")), StromEreignis(name: "delta", daten: "Größe · 先生"))
        XCTAssertEqual(lies("event: delta\ndata: abgerissen"), [])
    }

    func testEinrueckungLeereDatenUndNameJeEreignis() {
        // nur ein Leerzeichen nach dem Doppelpunkt fällt weg: eingerückter Code bleibt eingerückt
        XCTAssertEqual(lies("data:     x = 1\ndata:ohne\n\n"), [StromEreignis(name: "message", daten: "    x = 1\nohne")])
        XCTAssertEqual(lies("event: fertig\ndata: \n\ndata: danach\n\n"), [StromEreignis(name: "fertig", daten: ""), StromEreignis(name: "message", daten: "danach")])
    }

    func testKommentareFremdeFelderUndCRLF() {
        XCTAssertEqual(lies(": ping\r\nid: 7\r\nretry: 100\r\nevent: fehler\r\ndata: Ein Satz: mit Doppelpunkt.\r\n\r\n"),
                       [StromEreignis(name: "fehler", daten: "Ein Satz: mit Doppelpunkt.")])
        XCTAssertEqual(lies("\n\nevent: delta\n\n: nichts\n\n"), [])  // ohne Daten kein Ereignis
        XCTAssertNil(SenseiEreignis(StromEreignis(name: "neu", daten: "x")))
        XCTAssertEqual(SenseiEreignis(StromEreignis(name: "fehler", daten: "Satz.")), .fehler("Satz."))
    }
}
