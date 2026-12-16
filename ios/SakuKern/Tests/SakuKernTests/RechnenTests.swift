import XCTest
@testable import SakuKern

final class RechnenTests: XCTestCase {
    func testUebersicht() throws {
        let uebersicht: Rechnen.Uebersicht = try beispiel("rechnen-uebersicht")
        XCTAssertEqual(uebersicht.heute, .init(gerechnet: 0, richtig: 0, ziel: 5))
        XCTAssertEqual(uebersicht.sprint, .init(anzahl: 5, minuten: 15, punkte: 20))
        XCTAssertEqual(uebersicht.gruppen.first?.name, "Netzwerk")
        let subnetz = try XCTUnwrap(uebersicht.gruppen.first?.arten.first)
        XCTAssertEqual(subnetz.art, "subnetz")
        XCTAssertEqual(subnetz.stand, "Noch nicht gerechnet")
        XCTAssertEqual(uebersicht.faellig, uebersicht.gruppen.flatMap(\.arten).filter(\.faellig).count)
    }

    func testAufgabeMitFeldern() throws {
        let aufgabe: Rechnen.Aufgabe = try beispiel("rechnen-aufgabe")
        XCTAssertEqual(aufgabe.art, "subnetz")
        XCTAssertEqual(aufgabe.seed, 7)
        XCTAssertEqual(aufgabe.artTitel, "Subnetting")
        XCTAssertEqual(aufgabe.felder.map(\.typ), ["zahl", "zahl", "ip", "ip"])
        XCTAssertEqual(aufgabe.felder.first?.einheit, "Bit")
        XCTAssertNil(aufgabe.tabelle)
        XCTAssertFalse(aufgabe.ausfuehren)
        XCTAssertEqual(aufgabe.frageHtml?.hasPrefix("<!doctype html>"), true)
    }

    func testAufgabeMitTabelleUndSql() throws {
        let vlsm: Rechnen.Aufgabe = try beispiel("rechnen-aufgabe-tabelle")
        let tabelle = try XCTUnwrap(vlsm.tabelle)
        XCTAssertEqual(tabelle.kopf.first, "Abteilung")
        XCTAssertEqual(tabelle.zeilen.first?[1], .init(text: nil, feld: "0_netz"))
        XCTAssertNotNil(tabelle.zeilen.first?.first?.text)
        // jede Feld-Zelle gehört zu einem Feld der Aufgabe
        XCTAssertTrue(Set(tabelle.zeilen.joined().compactMap(\.feld)).isSubset(of: Set(vlsm.felder.map(\.name))))

        let sql: Rechnen.Aufgabe = try beispiel("rechnen-aufgabe-sql")
        XCTAssertTrue(sql.ausfuehren)
        XCTAssertEqual(sql.felder.map(\.typ), ["sql"])
        XCTAssertEqual(sql.felder.first?.platzhalter, "SELECT …")
        XCTAssertNotNil(sql.beispieldatenHtml)
        let lauf: Rechnen.Laufergebnis = try beispiel("rechnen-ausfuehren")
        XCTAssertNotNil(lauf.ergebnisHtml)
    }

    func testErgebnisMitLoesungUndDenkfehler() throws {
        let ergebnis: Rechnen.Ergebnis = try beispiel("rechnen-ergebnis")
        XCTAssertEqual(ergebnis.stufe, 2)
        XCTAssertEqual(ergebnis.urteil, "3 von 4 richtig.")
        let falsch = try XCTUnwrap(ergebnis.felder.first { !$0.richtig })
        XCTAssertEqual(falsch.loesung, "22")
        XCTAssertNotNil(falsch.denkfehler)
        XCTAssertNil(ergebnis.felder.first { $0.richtig }?.loesung)
        XCTAssertNotNil(ergebnis.rechenwegHtml)
        XCTAssertNil(ergebnis.inPruefungen)
    }

    /// Feldnamen wie „A“ und „0_netz“ kommen unverändert beim Server an, die Schlüssel des Rumpfs in snake_case.
    func testVersuchAlsRumpf() throws {
        let aufgabe: Rechnen.Aufgabe = try beispiel("rechnen-aufgabe")
        XCTAssertEqual(aufgabe.eingaben(["hosts": "1.022"]).map(\.wert), ["", "1.022", "", ""])
        let versuch = Rechnen.Versuch(seed: 7, start: 1, eingaben: [.init(name: "A", wert: "1,5"), .init(name: "0_netz", wert: "10.0.0.0")], aufgeben: false)
        let rumpf = try XCTUnwrap(JSONSerialization.jsonObject(with: Schnittstelle.schreiber.encode(versuch)) as? [String: Any])
        XCTAssertEqual(rumpf["seed"] as? Int, 7)
        XCTAssertEqual(rumpf["aufgeben"] as? Bool, false)
        XCTAssertEqual(rumpf["eingaben"] as? [[String: String]], [["name": "A", "wert": "1,5"], ["name": "0_netz", "wert": "10.0.0.0"]])
    }

    func testSprint() throws {
        let eckdaten: Rechnen.SprintEckdaten = try beispiel("rechnen-sprint")
        let sprint: Rechnen.Sprint = try beispiel("rechnen-sprint-neu")
        XCTAssertEqual(sprint.aufgaben.count, eckdaten.anzahl)
        XCTAssertEqual(sprint.minuten, 15)
        XCTAssertEqual(Set(sprint.aufgaben.map(\.art)).count, 5)

        let erstes = try XCTUnwrap(sprint.aufgaben.first?.felder.first?.name)
        let abgabe = sprint.abgabe([[erstes: "42"]] + Array(repeating: [:], count: 4))
        XCTAssertEqual(abgabe.aufgaben.map(\.seed), sprint.aufgaben.map(\.seed))
        XCTAssertEqual(abgabe.eingaben.map(\.count), sprint.aufgaben.map(\.felder.count))
        XCTAssertEqual(abgabe.eingaben.first?.first, .init(name: erstes, wert: "42"))

        let ergebnis: Rechnen.Sprintergebnis = try beispiel("rechnen-sprint-ergebnis")
        XCTAssertEqual(ergebnis.aufgaben.count, 5)
        XCTAssertEqual(ergebnis.aufgaben.first?.punkteText, "20 von 20 Punkten")
        XCTAssertEqual(ergebnis.aufgaben.map(\.rechenwegOffen), [false, true, true, true, true])
        XCTAssertTrue(ergebnis.noteText.hasPrefix("Note "))
        XCTAssertFalse(ergebnis.bestanden)
    }

    func testFormelsammlungUndSuche() throws {
        let sammlung: Rechnen.Formelsammlung = try beispiel("rechnen-formeln")
        XCTAssertEqual(sammlung.gruppen.first?.karten.first?.art, "subnetz")
        XCTAssertNotNil(sammlung.gruppen.first?.karten.first?.formelnHtml)
        XCTAssertEqual(sammlung.gefiltert("  "), sammlung.gruppen)
        let treffer = sammlung.gefiltert("raid")
        XCTAssertTrue(treffer.flatMap(\.karten).contains { $0.art == "raid" })
        XCTAssertLessThan(treffer.flatMap(\.karten).count, sammlung.gruppen.flatMap(\.karten).count)
        XCTAssertTrue(sammlung.gefiltert("gibtesnichtxyz").isEmpty)
    }
}
