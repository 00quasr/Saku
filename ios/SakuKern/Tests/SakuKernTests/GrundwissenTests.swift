import XCTest
@testable import SakuKern

final class GrundwissenTests: XCTestCase {
    func testBegriffsKarte() throws {
        let stand: Grundwissen = try beispiel("grundwissen-karte")
        XCTAssertEqual(stand.zustand.runde, [])
        XCTAssertFalse(stand.umgekehrt)
        XCTAssertEqual(stand.etikett, "Grundwissen · 0 fällig · 7 neu")
        XCTAssertNil(stand.abschluss)
        let karte = try XCTUnwrap(stand.karte)
        XCTAssertEqual(karte.name, "Bubblesort")
        XCTAssertEqual(karte.haeufigkeit, "1× in deinen Prüfungen")
        XCTAssertEqual(karte.optionen, [])
        XCTAssertTrue(try XCTUnwrap(karte.definitionHtml).hasPrefix("<!doctype html>"))
        XCTAssertEqual(karte.fundstellen.flatMap { Ziel(pfad: $0.pfad) }?.reiter, .themen)
    }

    func testUmgekehrtMitRueckmeldung() throws {
        let frage: Grundwissen = try beispiel("grundwissen-umgekehrt")
        let karte = try XCTUnwrap(frage.karte)
        XCTAssertTrue(frage.umgekehrt)
        XCTAssertNil(karte.name)
        XCTAssertEqual(karte.frage, "Welcher Begriff ist gemeint?")
        XCTAssertEqual(karte.optionen.count, 4)
        XCTAssertTrue(karte.optionen.contains(.init(id: karte.id, name: "Bubblesort")))

        let gewaehlt: Grundwissen = try beispiel("grundwissen-gewaehlt")
        XCTAssertEqual(gewaehlt.rueckmeldung, .init(richtig: true, text: "Richtig: Bubblesort."))
        XCTAssertEqual(gewaehlt.zustand.runde, [karte.id])
        XCTAssertNotNil(gewaehlt.karte)
    }

    func testAbschluss() throws {
        let ende: Grundwissen = try beispiel("grundwissen-abschluss")
        XCTAssertNil(ende.karte)
        let abschluss = try XCTUnwrap(ende.abschluss)
        XCTAssertEqual(abschluss.titel, "Noch keine Begriffs-Karten.")
        XCTAssertEqual(abschluss.weiter.map(\.titel), ["Zu Heute", "Aufgaben üben"])
    }

    /// Der Zustand geht zurück, wie er kam, und nur ergebnis oder wahl geht mit.
    func testSchritt() throws {
        let stand: Grundwissen = try beispiel("grundwissen-gewaehlt")
        let rumpf = try Schnittstelle.schreiber.encode(GrundwissenSchritt(zustand: stand.zustand, wahl: 3))
        let gelesen = try XCTUnwrap(JSONSerialization.jsonObject(with: rumpf) as? [String: Any])
        XCTAssertEqual(Set(gelesen.keys), ["zustand", "wahl"])
        XCTAssertEqual((gelesen["zustand"] as? [String: [Int]])?["runde"], stand.zustand.runde)
    }

    /// Üben verweist am Ende einer Runde auf Grundwissen; das Ziel bleibt im Bereich Üben.
    func testVerweisAusDemAbschlussVonUeben() throws {
        let ende: UebenRunde = try beispiel("keiko-abschluss")
        let verweis = try XCTUnwrap(ende.abschluss?.weiter.last)
        XCTAssertEqual(verweis, UebenVerweis(titel: "Grundwissen", pfad: "/keiko/grundwissen"))
        XCTAssertEqual(Ziel(pfad: verweis.pfad)?.reiter, .ueben)
        XCTAssertEqual(Ziel(pfad: verweis.pfad)?.rest, ["grundwissen"])
    }
}
