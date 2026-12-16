import XCTest
@testable import SakuKern

final class PruefungTests: XCTestCase {
    func testUebersicht() throws {
        let uebersicht: Pruefung.Uebersicht = try beispiel("shiken-uebersicht")
        XCTAssertNil(uebersicht.leer)
        XCTAssertTrue(uebersicht.motto.hasPrefix("Viel Erfolg."))
        let schnelltest = try XCTUnwrap(uebersicht.bereiche.last)
        XCTAssertEqual(schnelltest.bereich, "WiSo-Schnelltest")
        XCTAssertEqual(schnelltest.etikett, "Schnelltest")
        XCTAssertEqual(schnelltest.name, "WiSo gemischt")
        XCTAssertNotNil(schnelltest.hinweis)
        XCTAssertEqual(uebersicht.bereiche.first?.eckdaten, "90 Minuten · 2 Aufgaben · aus 2 Prüfungen")
        XCTAssertNil(uebersicht.bereiche.first?.hinweis)
        XCTAssertEqual(uebersicht.laufend?.id, uebersicht.verlauf.first?.id)
        XCTAssertEqual(uebersicht.laufend?.gesperrt, "Es läuft schon eine Simulation")
        XCTAssertEqual(uebersicht.verlauf.map(\.stand), ["laeuft", "fertig", "fertig"])
        XCTAssertEqual(uebersicht.verlauf.map(\.bestanden), [nil, false, true])
        XCTAssertEqual(uebersicht.verlauf.last?.note, "1 · sehr gut")
        XCTAssertEqual(uebersicht.verlauf.last?.punkte, 100)
        XCTAssertNil(uebersicht.verlauf.first?.punkte)
    }

    func testHochrechnung() throws {
        let hochrechnung = try beispiel("shiken-uebersicht", als: Pruefung.Uebersicht.self).hochrechnung
        XCTAssertEqual(hochrechnung.punkte, 70)
        XCTAssertEqual(hochrechnung.note, "Punkte · Note 3")
        XCTAssertEqual(hochrechnung.bestanden, false)
        XCTAssertEqual(hochrechnung.urteil, "nicht bestanden")
        XCTAssertEqual(hochrechnung.zeilen.map(\.einstellung), ["note_ap1", "note_projekt", "note_pb2", "note_pb3", "note_wiso"])
        XCTAssertEqual(hochrechnung.zeilen.map(\.gewicht), ["20 %", "50 %", "10 %", "10 %", "10 %"])
        let geschaetzt = try XCTUnwrap(hochrechnung.zeilen.first { $0.einstellung == "note_pb3" })
        XCTAssertNil(geschaetzt.eigenePunkte)
        XCTAssertNotNil(geschaetzt.punkte)
        XCTAssertEqual(geschaetzt.quelle, "letzte Simulation")
        XCTAssertEqual(hochrechnung.zeilen.first?.eigenePunkte, 60)
        XCTAssertEqual(hochrechnung.regeln.count, 5)
        XCTAssertEqual(hochrechnung.regeln.last?.erfuellt, false)
        XCTAssertEqual(hochrechnung.ergaenzungen.count, 1)
    }

    func testHeftMitGespeichertenAntworten() throws {
        let stand: Pruefung.Stand = try beispiel("shiken-simulation")
        XCTAssertNil(stand.auswertung)
        let heft = try XCTUnwrap(stand.simulation)
        XCTAssertEqual(heft.dauerMin, 90)
        XCTAssertLessThanOrEqual(heft.rest, 5400)
        XCTAssertEqual(heft.daten, "3 Aufgaben · 90 Minuten Prüfungszeit · 48 Punkte")
        XCTAssertEqual(heft.hinweise.count, 3)
        XCTAssertEqual(heft.aufgaben.map(\.titel), ["1. Aufgabe (10 Punkte)", "2. Aufgabe (18 Punkte)", "3. Aufgabe (20 Punkte)"])
        XCTAssertEqual(heft.aufgaben.first?.zeit, "≈ 19 min")
        XCTAssertNotNil(heft.aufgaben.first?.kontextHtml)
        XCTAssertEqual(heft.teile.map(\.kennung), ["b)", "c)", "a)", "b)", "a)", "b)", "c)"])
        XCTAssertEqual(heft.teile.map(\.teilaufgabe.antwort.art), [.einfach, .code, .sql, .frei, .sql, .zuordnung, .reihenfolge])
        XCTAssertTrue(heft.teile.allSatisfy { $0.teilaufgabe.kontextHtml == nil })  // steht einmal über der Aufgabe

        // was gespeichert ist, wird wieder zur Eingabe der App
        XCTAssertEqual(heft.teile[0].eingabe.wert.wahl, ["2"])
        XCTAssertEqual(heft.teile[1].eingabe.wert, AntwortWert(fuer: heft.teile[1].teilaufgabe.antwort))  // Code: die Vorlage
        XCTAssertEqual(heft.teile[3].eingabe.wert.text, "Lager und Artikel trennen\n  mit Fremdschlüssel")
        XCTAssertEqual(heft.teile[5].eingabe.wert.ziel, ["1": "1"])
        XCTAssertEqual(heft.teile[6].eingabe.wert.position, ["1": "2", "2": "1"])

        let gespeichert: Pruefung.Gespeichert = try beispiel("shiken-gespeichert")
        XCTAssertTrue(gespeichert.meldung.hasPrefix("Gespeichert um "))
        XCTAssertGreaterThan(gespeichert.rest, 0)
    }

    /// Gelesen und wieder geschickt kommt beim Server dasselbe an: Schlüssel in snake_case, „1“ bleibt „1“.
    func testAntwortenAlsRumpf() throws {
        let heft = try XCTUnwrap(try beispiel("shiken-simulation", als: Pruefung.Stand.self).simulation)
        let werte = Dictionary(uniqueKeysWithValues: heft.teile.suffix(2).map { ($0.id, $0.eingabe.wert) })
        let rumpf = try JSONSerialization.jsonObject(with: Schnittstelle.schreiber.encode(Pruefung.Antworten(werte))) as? NSDictionary
        XCTAssertEqual(rumpf, ["antworten": [
            ["teilaufgabe_id": 13, "eingabe": ["wahl": [String](), "zahl": "", "text": "", "position": [[String: String]](), "ziel": [["wert": "1", "ziel": "1"]]]],
            ["teilaufgabe_id": 14, "eingabe": ["wahl": [String](), "zahl": "", "text": "", "ziel": [[String: String]](),
                                               "position": [["wert": "1", "platz": "2"], ["wert": "2", "platz": "1"]]]],
        ]])
        let punkte = try JSONSerialization.jsonObject(with: Schnittstelle.schreiber.encode(Pruefung.Punkte([9: "2,5", 7: "4"]))) as? NSDictionary
        XCTAssertEqual(punkte, ["punkte": [["teilaufgabe_id": 7, "punkte": "4"], ["teilaufgabe_id": 9, "punkte": "2,5"]]])
        let start = try JSONSerialization.jsonObject(with: Schnittstelle.schreiber.encode(Pruefung.Start(bereich: "WiSo-Schnelltest"))) as? NSDictionary
        XCTAssertEqual(start, ["bereich": "WiSo-Schnelltest"])
    }

    func testAuswertungOffen() throws {
        let stand: Pruefung.Stand = try beispiel("shiken-auswertung-offen")
        XCTAssertNil(stand.simulation)
        let auswertung = try XCTUnwrap(stand.auswertung)
        XCTAssertFalse(auswertung.fertig)
        XCTAssertNil(auswertung.ergebnis)
        XCTAssertEqual(auswertung.erklaerung?.hasPrefix("Abgegeben."), true)
        XCTAssertEqual(auswertung.teilaufgaben.map(\.vorbelegt), ["4", nil, "4", nil, "0", "4", "6"])
        XCTAssertEqual(auswertung.teilaufgaben.map(\.von), ["von 4", "von 6", "von 8", "von 10", "von 6", "von 8", "von 6"])

        let wahl = auswertung.teilaufgaben[0]
        XCTAssertEqual(wahl.marken?.map(\.richtig), [nil, true, nil])
        XCTAssertNil(wahl.eigene)
        XCTAssertEqual(wahl.eingabe.wert.wahl, ["2"])
        XCTAssertEqual(wahl.auto, .init(text: "automatisch bewertet", fehler: false))
        let sql = auswertung.teilaufgaben[2]
        XCTAssertNil(sql.marken)
        XCTAssertEqual(sql.eigene?.hasPrefix("SELECT lager_id"), true)
        XCTAssertEqual(sql.auto?.text, "automatisch bewertet: 1 Zeile fehlt.")
        XCTAssertEqual(auswertung.teilaufgaben[4].auto?.fehler, true)
        let frei = auswertung.teilaufgaben[3]
        XCTAssertNil(frei.auto)
        XCTAssertNotNil(frei.stichpunkteHtml)
        XCTAssertNotNil(frei.loesungHtml)
        XCTAssertNil(auswertung.teilaufgaben[1].eigene)  // nur die Vorlage: keine Antwort
        XCTAssertEqual(auswertung.teilaufgaben[6].marken?.map(\.hinweis), ["Platz 2", "Platz 1"])
    }

    func testAuswertungFertig() throws {
        let auswertung = try XCTUnwrap(try beispiel("shiken-auswertung", als: Pruefung.Stand.self).auswertung)
        XCTAssertTrue(auswertung.fertig)
        XCTAssertNil(auswertung.erklaerung)
        let ergebnis = try XCTUnwrap(auswertung.ergebnis)
        XCTAssertFalse(ergebnis.bestanden)
        XCTAssertTrue(ergebnis.satz.hasPrefix("Noch nicht. Die meisten Punkte kosteten: "))
        XCTAssertEqual(ergebnis.punkte, "21,5 von 48 Punkten · umgerechnet 45 von 100 · Note 5 · mangelhaft")
        XCTAssertEqual(ergebnis.fehlerkorb.flatMap(Ziel.init(pfad:))?.reiter, .ueben)
        XCTAssertEqual(auswertung.teilaufgaben.map(\.erreicht), ["4 von 4", "0 von 6", "4 von 8", "7,5 von 10", "6 von 6", "0 von 8", "0 von 6"])
        XCTAssertEqual(auswertung.teilaufgaben[0].bewertet, "automatisch bewertet")
        XCTAssertEqual(auswertung.teilaufgaben[4].bewertet, "selbst bewertet, automatisch wären es 0")
        XCTAssertNil(auswertung.teilaufgaben[3].bewertet)
        XCTAssertTrue(auswertung.teilaufgaben.allSatisfy { $0.vorbelegt == nil && $0.auto == nil && $0.stichpunkteHtml == nil })
    }
}
