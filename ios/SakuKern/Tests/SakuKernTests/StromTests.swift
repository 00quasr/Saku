import XCTest
@testable import SakuKern

/// Der Leser bekommt feste Eingaben, kein Netz: die Zeilen, wie der Server sie schreibt (tests/test_api_sensei.py).
final class StromTests: XCTestCase {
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
