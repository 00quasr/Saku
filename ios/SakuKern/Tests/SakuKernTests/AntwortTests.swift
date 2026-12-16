import XCTest
@testable import SakuKern

final class AntwortTests: XCTestCase {
    private func antwort(_ name: String) throws -> Antwort {
        try XCTUnwrap(try beispiel(name, als: UebenRunde.self).karte).teilaufgabe.antwort
    }

    func testAntwortartenAusDenBeispielen() throws {
        let zuordnung = try antwort("keiko-karte-zuordnung")
        XCTAssertEqual(zuordnung.art, .zuordnung)
        XCTAssertEqual(zuordnung.optionen.map(\.text), ["Preis", "Support"])
        XCTAssertEqual(zuordnung.ziele, [AntwortOption(wert: "1", text: "weich"), AntwortOption(wert: "2", text: "hart")])

        let tabelle = try antwort("keiko-karte-tabelle")
        XCTAssertEqual(tabelle.art, .tabelle)
        XCTAssertEqual(tabelle.zeilen, [["Kriterium", "Gewicht"], ["Preis", ""], ["Service", ""]])

        let sql = try beispiel("keiko-karte-sql", als: UebenRunde.self).karte?.teilaufgabe
        XCTAssertEqual(sql?.antwort.art, .sql)
        XCTAssertEqual(sql?.antwort.sandbox, true)
        XCTAssertEqual(sql?.pruefbar, true)
    }

    func testUnbekannteArtBleibtFreitext() throws {
        let json = Data(#"{"art": "hologramm", "optionen": [], "ziele": [], "einheit": "", "vorlage": "", "zeilen": [], "sandbox": false}"#.utf8)
        XCTAssertEqual(try Schnittstelle.lies(json, status: 200) as Antwort, Antwort(art: .frei, optionen: [], ziele: [], einheit: "", vorlage: "", zeilen: [], sandbox: false))
    }

    /// Der Server liest position und ziel als Paare (api/keiko.py: eingabe); „A“ muss „A“ bleiben.
    func testWertWieDerServerIhnErwartet() throws {
        var wert = AntwortWert()
        wert.wahl = ["A", "C"]
        wert.zahl = "7,4"
        wert.position = ["B": "1", "A": "2"]
        wert.ziel = ["A": "2"]
        wert.text = "SELECT 1"
        let gelesen = try JSONSerialization.jsonObject(with: Schnittstelle.schreiber.encode(["eingabe": wert])) as? NSDictionary
        XCTAssertEqual(gelesen, ["eingabe": [
            "wahl": ["A", "C"], "zahl": "7,4", "text": "SELECT 1",
            "position": [["wert": "A", "platz": "2"], ["wert": "B", "platz": "1"]],
            "ziel": [["wert": "A", "ziel": "2"]],
        ]])
    }

    func testCodeBeginntMitDerVorlage() {
        let code = Antwort(art: .code, optionen: [], ziele: [], einheit: "", vorlage: "summe = 0\n", zeilen: [], sandbox: false)
        XCTAssertEqual(AntwortWert(fuer: code).text, "summe = 0\n")
        let tabelle = Antwort(art: .tabelle, optionen: [], ziele: [], einheit: "", vorlage: "| a | |", zeilen: [["a", ""]], sandbox: false)
        XCTAssertEqual(AntwortWert(fuer: tabelle), AntwortWert())
    }

    func testTabelleAlsMarkdownUndZurueck() throws {
        let tabelle = try antwort("keiko-karte-tabelle")
        XCTAssertEqual(tabelle.tabelle(aus: ""), tabelle.zeilen)
        var zeilen = tabelle.zeilen
        zeilen[1][1] = "40 %"
        let text = Antwort.markdown(zeilen)
        XCTAssertEqual(text, "| Kriterium | Gewicht |\n| Preis | 40 % |\n| Service |  |")
        XCTAssertEqual(tabelle.tabelle(aus: text), zeilen)
        XCTAssertEqual(tabelle.tabelle(aus: "kein Markdown"), tabelle.zeilen)
    }
}
