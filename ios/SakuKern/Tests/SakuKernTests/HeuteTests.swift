import XCTest
@testable import SakuKern

final class HeuteTests: XCTestCase {
    func testHeute() throws {
        let heute: Heute = try beispiel("heute")
        XCTAssertFalse(heute.leer)
        XCTAssertEqual(heute.weiter, Heute.Knopf(titel: "Los geht’s", pfad: "/keiko/"))
        XCTAssertEqual(heute.knoepfe.first?.pfad, "/keiko/?modus=fehler")
        XCTAssertEqual(heute.termin.tage, 60)
        XCTAssertEqual(heute.ziel.neuOffen, 8)
        XCTAssertEqual(heute.ziel.wdhOffen, 3)
        XCTAssertEqual(heute.rechnen?.ziel, 5)
        XCTAssertEqual(heute.reife.rot, 2)
        XCTAssertEqual(heute.station?.steine.first, "aktuell")
        XCTAssertEqual(heute.lernserie.woche.count, 7)
        XCTAssertEqual(heute.luecken.first?.operator, "Nennen")
        XCTAssertEqual(heute.rueckblick?.zahlen.first?.zusatz, "↑ Vorwoche 0")
        XCTAssertEqual(heute.rueckblick?.schwaechstes?.name, "Modellierung mit UML")
        // die Verweise sind Ziele, die der Wegweiser kennt
        XCTAssertEqual(Ziel(pfad: heute.themen[0].pfad)?.reiter, .ueben)
        XCTAssertEqual(heute.station.flatMap { Ziel(pfad: $0.pfad) }?.reiter, .lernpfad)
    }

    func testHeuteAufLeererDatenbank() throws {
        let heute: Heute = try beispiel("heute_leer")
        XCTAssertTrue(heute.leer)
        XCTAssertNil(heute.termin.tage)
        XCTAssertNil(heute.station)
        XCTAssertNil(heute.rueckblick)
        XCTAssertEqual(heute.ziel.ziel, 0)
    }

    func testFahrplan() throws {
        let fahrplan: Fahrplan = try beispiel("fahrplan")
        XCTAssertFalse(fahrplan.leer)
        XCTAssertEqual(fahrplan.titel, "Bis zur AP2")
        XCTAssertEqual(fahrplan.kennzahlen.map(\.etikett), ["Bis zur Prüfung", "Lerntage", "Tempo heute"])
        XCTAssertEqual(fahrplan.prognose.count, 14)
        XCTAssertEqual(fahrplan.prognose.first?.heute, true)
        XCTAssertEqual(fahrplan.tempo.titel, "3 neue am Tag")
        XCTAssertNil(fahrplan.tempo.hinweis)
        XCTAssertEqual(fahrplan.abdeckung.bereiche.first?.themen.first?.name, "Projektmanagement")
        XCTAssertEqual(fahrplan.gewinn.first?.punkte, "+32 P.")
        XCTAssertEqual(fahrplan.meilensteine.last?.titel, "Prüfung AP2")
    }

    func testFahrplanAufLeererDatenbank() throws {
        let fahrplan: Fahrplan = try beispiel("fahrplan_leer")
        XCTAssertTrue(fahrplan.leer)
        XCTAssertTrue(fahrplan.gewinn.isEmpty)
        XCTAssertTrue(fahrplan.abdeckung.bereiche.isEmpty)
    }

    func testTagesdatum() {
        XCTAssertEqual(Tagesdatum.datum("2027-04-28").map(Tagesdatum.text), "2027-04-28")
        XCTAssertNil(Tagesdatum.datum("bald"))
    }
}
