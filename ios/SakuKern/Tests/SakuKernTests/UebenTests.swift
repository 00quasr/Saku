import XCTest
@testable import SakuKern

final class UebenTests: XCTestCase {
    func testKarteDerTagesrunde() throws {
        let runde: UebenRunde = try beispiel("keiko-karte")
        XCTAssertEqual(runde.rundenname, "Weiterlernen")
        XCTAssertEqual(runde.zustand.runde, [])
        XCTAssertNil(runde.abschluss)
        let karte = try XCTUnwrap(runde.karte)
        XCTAssertEqual(karte.teilaufgabe.kennung, "Sommer 2023 · Aufgabe 1 a")
        XCTAssertEqual(karte.teilaufgabe.punkteText, "6 Punkte")
        XCTAssertEqual(karte.teilaufgabe.antwort.art, .frei)
        XCTAssertEqual(karte.themaPfad, ["Projektmanagement", "Netzplan"])
        XCTAssertEqual(karte.operatoren.map(\.name), ["Ermitteln"])
        XCTAssertEqual(karte.rechenart.flatMap { Ziel(pfad: $0.pfad) }?.reiter, .rechnen)
        XCTAssertEqual(karte.aehnlich.first.flatMap { Ziel(pfad: $0.pfad) }?.parameter, ["teilaufgabe": "2"])
        XCTAssertTrue(try XCTUnwrap(karte.teilaufgabe.aufgabeHtml).hasPrefix("<!doctype html>"))
    }

    func testNachDemBewertenUndAbschluss() throws {
        let weiter: UebenRunde = try beispiel("keiko-bewertet")
        XCTAssertEqual(weiter.zustand.runde, [1])
        XCTAssertEqual(weiter.rueckmeldung?.hasPrefix("Sommer 2023 · Aufgabe 1 a: wieder dran"), true)
        XCTAssertNotNil(weiter.karte)

        let ende: UebenRunde = try beispiel("keiko-abschluss")
        XCTAssertNil(ende.karte)
        XCTAssertNil(ende.zustand.start)
        let abschluss = try XCTUnwrap(ende.abschluss)
        XCTAssertEqual(abschluss.art, "tagesziel")
        XCTAssertEqual(abschluss.titel, "Tagesziel geschafft.")
        XCTAssertEqual(abschluss.lernserieText, "Tag in Folge gelernt")
        XCTAssertEqual(abschluss.weiter.first, UebenVerweis(titel: "Weiter üben", pfad: "/keiko/?extra=1"))
        XCTAssertEqual(Ziel(pfad: abschluss.weiter[0].pfad)?.parameter, ["extra": "1"])
    }

    /// Der Zustand kommt so zurück, wie er kam, und nur gesetzte Felder des Schritts gehen mit.
    func testSchrittSchicktDenZustandZurueck() throws {
        let runde: UebenRunde = try beispiel("keiko-bewertet")
        let rumpf = try Schnittstelle.schreiber.encode(UebenSchritt(zustand: runde.zustand, ergebnis: 3, antwort: "Gewählt: 2"))
        let gelesen = try XCTUnwrap(JSONSerialization.jsonObject(with: rumpf) as? [String: Any])
        XCTAssertEqual(Set(gelesen.keys), ["zustand", "ergebnis", "antwort"])
        XCTAssertEqual(gelesen["ergebnis"] as? Int, 3)
        XCTAssertEqual(try Schnittstelle.leser.decode(UebenZustand.self, from: JSONSerialization.data(withJSONObject: gelesen["zustand"]!)), runde.zustand)
    }

    func testLoesungMitStichpunkten() throws {
        let loesung: UebenLoesung = try beispiel("keiko-loesung")
        let abgleich = try XCTUnwrap(loesung.abgleich)
        XCTAssertEqual(abgleich.vorschlag, 2)
        XCTAssertEqual(abgleich.vorschlagText, "Vorschlag: Teilweise (2)")
        XCTAssertEqual(abgleich.punkte.map(\.erkannt), [false, true])
        XCTAssertEqual(abgleich.punkte[1].teile, [.init(text: "Zweigüberdeckung", treffer: true)])
        XCTAssertNotNil(loesung.loesungHtml)
    }

    func testPruefung() throws {
        let auswahl: UebenPruefung = try beispiel("keiko-pruefung")
        XCTAssertEqual(auswahl.ergebnis, 1)
        XCTAssertEqual(auswahl.urteil, "Leider falsch.")
        XCTAssertEqual(auswahl.punkteText, "0 von 8 Punkten")
        XCTAssertEqual(auswahl.marken, [AntwortMarke(wert: "1", richtig: false, hinweis: nil), AntwortMarke(wert: "2", richtig: true, hinweis: nil)])

        let sql: UebenPruefung = try beispiel("keiko-pruefung-sql")
        XCTAssertNil(sql.marken)
        XCTAssertEqual(sql.hinweise, ["2 Spalten erwartet, 1 geliefert."])
        XCTAssertEqual(sql.zusammenfassung, "SELECT lager_id FROM artikel")
        XCTAssertNotNil(sql.vergleichHtml)
    }

    func testSandboxUndMarkieren() throws {
        let tabellen: UebenSqlErgebnis = try beispiel("keiko-sql")
        XCTAssertEqual(tabellen.ergebnisHtml?.contains("Beispieldaten"), true)
        XCTAssertEqual(try beispiel("keiko-markiert", als: UebenMarkiert.self), UebenMarkiert(markiert: true))
    }
}
