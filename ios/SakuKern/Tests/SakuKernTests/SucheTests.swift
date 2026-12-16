import XCTest
@testable import SakuKern

final class SucheTests: XCTestCase {
    func testTrefferInGruppen() throws {
        let ergebnis: Suchergebnis = try beispiel("suche")
        XCTAssertEqual(ergebnis.q, "daten")
        XCTAssertNil(ergebnis.hinweis)
        XCTAssertEqual(ergebnis.gruppen.map(\.titel), ["Themen", "Fachbegriffe", "Teilaufgaben", "Befehle"])
        let teilaufgabe = try XCTUnwrap(ergebnis.gruppen[2].treffer.first)
        XCTAssertEqual([teilaufgabe.art, teilaufgabe.status], ["teilaufgabe", "neu"])
        XCTAssertNotNil(teilaufgabe.untertitel)
        XCTAssertNil(ergebnis.gruppen[3].treffer.first?.untertitel)
        XCTAssertNil(ergebnis.gruppen[3].treffer.first?.status)
    }

    func testJedesZielKenntDieApp() throws {
        let ergebnis: Suchergebnis = try beispiel("suche")
        let treffer = ergebnis.gruppen.flatMap(\.treffer)
        for einer in treffer {
            XCTAssertNotNil(Ziel(pfad: einer.ziel), einer.ziel)
        }
        XCTAssertEqual(Set(treffer.map(\.id)).count, treffer.count)
        // Themen und Begriffe öffnet der Bereich Themen selbst als Notiz
        XCTAssertEqual(ergebnis.gruppen[0].treffer.compactMap { Notiz(pfad: $0.ziel) }, [.thema(16)])
        XCTAssertEqual(ergebnis.gruppen[1].treffer.compactMap { Notiz(pfad: $0.ziel) }, [.begriff(1)])
        XCTAssertEqual(ergebnis.gruppen[2].treffer.compactMap { Notiz(pfad: $0.ziel) }, [])
    }
}
