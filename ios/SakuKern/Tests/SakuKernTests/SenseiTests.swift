import XCTest
@testable import SakuKern

final class SenseiTests: XCTestCase {
    func testSenseiIstAus() throws {
        let stand: SenseiStand = try beispiel("sensei-aus")
        XCTAssertFalse(stand.bereit)
        XCTAssertEqual(stand.hinweis?.hasPrefix("Sensei braucht einen API-Schlüssel"), true)
        XCTAssertEqual(stand.nachrichten, [])
        XCTAssertEqual(stand.gespraech.count, 32)
        XCTAssertFalse(stand.einleitung.isEmpty)
        XCTAssertFalse(stand.platzhalter.isEmpty)
    }

    func testGespraechKommtVomServer() throws {
        let stand: SenseiStand = try beispiel("sensei-stand")
        XCTAssertTrue(stand.bereit)
        XCTAssertNil(stand.hinweis)
        XCTAssertEqual(stand.nachrichten.map(\.vonSensei), [false, true, false, true])
        XCTAssertEqual(stand.nachrichten[0], SenseiNachricht(vonSensei: false, text: "Was kam zu Normalformen?", antwortHtml: nil))
        let antwort = try XCTUnwrap(stand.nachrichten[1].antwortHtml)
        XCTAssertTrue(antwort.hasPrefix("<!doctype html>"))
        // die Quelle [T1] ist ein Link, den der Wegweiser in den Bereich Üben führt
        XCTAssertTrue(antwort.contains(#"href="/keiko/?teilaufgabe=1""#))
        XCTAssertEqual(Ziel(pfad: "/keiko/?teilaufgabe=1")?.reiter, .ueben)
    }

    func testAnfrageFuerDenStromOderBewertung() throws {
        let anfrage: SenseiAnfrage = try beispiel("sensei-anfrage")
        XCTAssertEqual(anfrage.anfrage?.count, 32)
        XCTAssertEqual(anfrage.titel, "Frag Sensei")
        XCTAssertNil(anfrage.bewertung)

        let geprueft: SenseiAnfrage = try beispiel("sensei-bewertung")
        XCTAssertNil(geprueft.anfrage)
        XCTAssertEqual(geprueft.titel, "Antwort prüfen")
        XCTAssertEqual(geprueft.bewertung, SenseiBewertung(
            punkte: 5, punkteText: "5 von 6 Punkten", note: "Note 2 · gut (geschätzt)", richtig: ["Pfad genannt"], fehlt: ["Dauer"],
            hinweis: "Nenne die Dauer.", vorschlag: 3, vorschlagText: "Vorschlag: 5 Punkte · Gewusst"))
    }

    func testErklaerungZumBegriff() throws {
        let erklaerung: SenseiErklaerung = try beispiel("sensei-erklaerung")
        XCTAssertEqual(erklaerung.erklaerungHtml?.contains("sensei-blase"), true)
    }

    private func rumpf(_ wert: some Encodable) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: Schnittstelle.schreiber.encode(wert)) as? [String: Any])
    }

    /// Nur was gesetzt ist, geht an den Server; die Übernahme nennt Sensei als Quelle und schickt den Zustand der Runde zurück.
    func testRuempfe() throws {
        let frage = try rumpf(SenseiFrage(teilaufgabe: 3, antwort: "A-C-E-F"))
        XCTAssertEqual(Set(frage.keys), ["teilaufgabe", "antwort"])
        XCTAssertEqual(frage["teilaufgabe"] as? Int, 3)
        XCTAssertEqual(Set(try rumpf(SenseiFrage(frage: "Was kam zu RAID?", gespraech: "abc")).keys), ["frage", "gespraech"])

        let runde: UebenRunde = try beispiel("keiko-bewertet")
        let uebernahme = try rumpf(SenseiUebernahme(zustand: runde.zustand, ergebnis: 3, punkte: 5, antwort: "A-C-E-F"))
        XCTAssertEqual(Set(uebernahme.keys), ["zustand", "ergebnis", "punkte", "antwort", "quelle"])
        XCTAssertEqual(uebernahme["quelle"] as? String, "sensei")
        XCTAssertEqual(uebernahme["punkte"] as? Double, 5)
    }
}
