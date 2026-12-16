import XCTest
@testable import SakuKern

final class LernpfadTests: XCTestCase {
    func testPfadMitStandUndStufe() throws {
        let pfad: Lernpfad = try beispiel("michi-pfad")
        XCTAssertEqual(pfad.stand, "Station 4 von 7")
        XCTAssertNil(pfad.leer)
        XCTAssertEqual(pfad.stationen.map(\.stand), ["geschafft", "geschafft", "leer", "aktuell", "gesperrt", "gesperrt", "gesperrt"])
        let erste = try XCTUnwrap(pfad.stationen.first)
        XCTAssertEqual([erste.titel, erste.standText, erste.fortschritt, erste.stufeZeichen, erste.stufeWort],
                       ["Projektmanagement", "geschafft", "3 von 3 sicher", "花", "Blüte"])
        let hier = try XCTUnwrap(pfad.stationen.first(where: \.aktuell))
        XCTAssertEqual([hier.ort, hier.standText], ["Station 4 von 7", "du bist hier"])
        XCTAssertEqual(pfad.stationen.filter(\.gesperrt).count, 3)
    }

    func testStationMitVerweisenInAndereBereiche() throws {
        let inhalt: LernpfadStationInhalt = try beispiel("michi-station")
        XCTAssertEqual(inhalt.station.titel, "Projektmanagement")
        XCTAssertNil(inhalt.gesperrtHinweis)
        XCTAssertEqual(inhalt.einfuehrungHtml?.hasPrefix("<!doctype html>"), true)
        // Sprünge sind Ziele, die der Wegweiser kennt
        XCTAssertEqual(inhalt.ueben.flatMap(Ziel.init(pfad:))?.reiter, .ueben)
        XCTAssertEqual(inhalt.themen.map(\.name), ["Projektmanagement"])
        XCTAssertEqual(inhalt.themen.first.flatMap { Notiz(pfad: $0.ziel) }, .thema(inhalt.themen[0].id))
        XCTAssertEqual(inhalt.rechentraining.first, .init(titel: "Netzplan", stand: "4 von 5 zuletzt richtig", ziel: "/rechnen/netzplan"))
        XCTAssertEqual(inhalt.rechentraining.compactMap { Ziel(pfad: $0.ziel)?.reiter }, [.rechnen, .rechnen])
        XCTAssertTrue(inhalt.miniTest.offen)
        XCTAssertFalse(inhalt.miniTest.laeuft)
        XCTAssertNil(inhalt.miniTest.zuletzt)
        XCTAssertTrue(inhalt.miniTest.text.hasSuffix("und die nächste wird frei."))
    }

    func testMiniTestMitTeilaufgaben() throws {
        let test: LernpfadTest = try beispiel("michi-test")
        XCTAssertNil(test.leer)
        XCTAssertEqual(test.aufgaben.map(\.id).sorted(), [1, 2, 3])
        // anklickbar prüft der Server, die Lösung kommt erst mit dem Prüfen; Freitext deckt man selbst auf
        let auswahl = try XCTUnwrap(test.aufgaben.first { $0.id == 1 })
        XCTAssertTrue(auswahl.serverPrueft)
        XCTAssertNil(auswahl.loesungHtml)
        XCTAssertEqual(auswahl.teilaufgabe.antwort.art, .einfach)
        XCTAssertEqual(auswahl.hinweis, "Ohne Prüfen wertet Saku die Antwort beim Auswerten selbst aus.")
        let frei = try XCTUnwrap(test.aufgaben.first { $0.id == 3 })
        XCTAssertEqual(frei.art, "vergleichen")
        XCTAssertNotNil(frei.loesungHtml)
        XCTAssertEqual(frei.teilaufgabe.punkte, 8)
    }

    func testPruefungUndErgebnis() throws {
        let pruefung: LernpfadPruefung = try beispiel("michi-pruefung")
        XCTAssertEqual(pruefung.punkte, 6)
        XCTAssertEqual(pruefung.hinweis, "automatisch bewertet")
        XCTAssertEqual(pruefung.marken, [AntwortMarke(wert: "A", richtig: nil, hinweis: nil), AntwortMarke(wert: "B", richtig: true, hinweis: nil)])
        XCTAssertNil(pruefung.abgleichHtml)

        let ergebnis: LernpfadErgebnis = try beispiel("michi-ergebnis")
        XCTAssertTrue(ergebnis.bestanden)
        XCTAssertEqual([ergebnis.titel, ergebnis.punkte, ergebnis.noetig], ["Station geschafft.", "16 von 18 Punkten · 89 %", "nötig: 80 %"])
        // „Weiter zu …“ führt zur nächsten Station, „Zum Lernpfad“ zurück auf den Pfad
        XCTAssertEqual(ergebnis.weiter.map { Ziel(pfad: $0.pfad).map(LernpfadOrt.weg) }, [[.station(2)], []])
    }

    func testOrteAusDerWebAdresse() throws {
        func weg(_ pfad: String) throws -> [LernpfadOrt] { LernpfadOrt.weg(try XCTUnwrap(Ziel(pfad: pfad))) }
        XCTAssertEqual(try weg("/michi/"), [])
        XCTAssertEqual(try weg("/michi/3"), [.station(3)])
        XCTAssertEqual(try weg("/michi/3/test"), [.station(3), .test(3)])
        XCTAssertEqual(try weg("/michi/x"), [])
        XCTAssertEqual(try weg("/keiko/3"), [])  // gehört dem anderen Bereich
    }

    func testAbgabeOhnePunkteUeberlaesstDemServerDasAuswerten() throws {
        var wert = AntwortWert()
        wert.wahl = ["B"]
        let abgabe = LernpfadAbgabe(antworten: [.init(id: 1, eingabe: wert, punkte: nil), .init(id: 3, eingabe: AntwortWert(), punkte: 7.5)])
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: Schnittstelle.schreiber.encode(abgabe)) as? [String: [[String: Any]]])
        let antworten = try XCTUnwrap(json["antworten"])
        XCTAssertEqual(antworten.map { $0["id"] as? Int }, [1, 3])
        XCTAssertNil(antworten[0]["punkte"])  // fehlt: der Server wertet die Eingabe selbst aus
        XCTAssertEqual((antworten[0]["eingabe"] as? [String: Any])?["wahl"] as? [String], ["B"])
        XCTAssertEqual(antworten[1]["punkte"] as? Double, 7.5)
    }
}
