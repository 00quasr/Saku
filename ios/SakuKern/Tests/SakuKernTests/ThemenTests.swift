import XCTest
@testable import SakuKern

final class ThemenTests: XCTestCase {
    func testGliederungAlsBaum() throws {
        let gliederung: ThemenGliederung = try beispiel("themen")
        XCTAssertEqual(gliederung.bereiche.first?.name, "Planen eines Softwareproduktes")
        XCTAssertEqual(gliederung.bereiche.first?.art, "bereich")
        let bluete = try XCTUnwrap(gliederung.bereiche.flatMap(\.kinder).first { $0.name == "Qualitätssicherung" })
        XCTAssertEqual([bluete.stufe, bluete.stufeZeichen, bluete.stufeWort, bluete.lernstand], ["bluete", "花", "Blüte", "100 % sicher"])
        XCTAssertEqual(bluete.kinder.map(\.name), ["Testverfahren"])
        XCTAssertEqual(bluete.kinder.first?.kinder, [])
        let datenbanken = try XCTUnwrap(gliederung.bereiche.flatMap(\.kinder).first { $0.name == "Datenbanken" })
        XCTAssertEqual(datenbanken.gewicht, "32 Punkte · 33,3 % aller Punkte")
        XCTAssertFalse(datenbanken.aufgeblueht)
        XCTAssertEqual(gliederung.lernfelder.first?.name, "LF5 Daten verwalten")
        XCTAssertEqual(gliederung.lernfelder.first?.untertitel, "2. Jahr · 1 Thema · 4 Teilaufgaben")
    }

    func testNotizZumThema() throws {
        let notiz: ThemaNotiz = try beispiel("themen_notiz")
        XCTAssertEqual(notiz.name, "Modellierung mit UML")
        XCTAssertEqual([notiz.stufeZeichen, notiz.stufeWort], ["芽", "Keim"])
        XCTAssertEqual(notiz.kennzahlen, "38 % sicher · 16 Punkte in den Prüfungen")
        XCTAssertEqual(notiz.lernstand.map(\.status), ["gruen", "gelb", "rot", "neu"])
        XCTAssertEqual(notiz.lernstand.map(\.anteil).reduce(0, +), 1, accuracy: 0.001)
        // Sprünge in andere Bereiche sind Ziele, die der Wegweiser kennt
        XCTAssertEqual(Ziel(pfad: notiz.ueben)?.reiter, .ueben)
        XCTAssertEqual(Ziel(pfad: notiz.ueben)?.parameter, ["thema": String(notiz.id)])
        XCTAssertEqual(notiz.rechnen, NotizSprung(titel: "Klassendiagramm", ziel: "/rechnen/klassen"))
        XCTAssertEqual(notiz.beschreibungHtml?.hasPrefix("<!doctype html>"), true)
        XCTAssertEqual(notiz.unterthemen.map(\.stufeWort), ["Samen", "Blüte"])
        XCTAssertEqual(notiz.voraussetzungen.map(\.name), ["Anforderungen"])
        XCTAssertEqual(notiz.folgen.map(\.name), ["Algorithmen"])
        XCTAssertEqual(notiz.begriffe.first?.name, "Assoziation")
        XCTAssertNil(notiz.begriffe.first?.untertitel)
        XCTAssertEqual(notiz.lernfelder.map(\.name), ["LF5 Daten verwalten"])
        let teilaufgabe = try XCTUnwrap(notiz.teilaufgaben.last)
        XCTAssertEqual([teilaufgabe.titel, teilaufgabe.status, teilaufgabe.punkte], ["Sommer 2023 · Aufgabe 2 b", "gruen", "6 P."])
        XCTAssertEqual(Ziel(pfad: teilaufgabe.ziel)?.parameter, ["teilaufgabe": String(teilaufgabe.id)])
    }

    func testNotizZuBegriffUndLernfeld() throws {
        let begriff: BegriffNotiz = try beispiel("begriff")
        XCTAssertEqual(begriff.name, "Fremdschlüssel")
        XCTAssertEqual(begriff.kennzahlen, "2 Fundstellen in den Prüfungen")
        XCTAssertEqual(begriff.erklaerungHtml?.contains("sensei-blase"), true)
        XCTAssertEqual(begriff.verwandt.map(\.name), ["Primärschlüssel"])
        XCTAssertEqual(begriff.fundstellen.count, 2)

        let lernfeld: LernfeldNotiz = try beispiel("lernfeld")
        XCTAssertEqual(lernfeld.etikett, "Lernfeld 5 · 2. Ausbildungsjahr")
        XCTAssertEqual(lernfeld.kennzahlen, "80 Unterrichtsstunden · 4 Teilaufgaben in den Prüfungen")
        XCTAssertEqual(lernfeld.themen.first?.untertitel, "4 Teilaufgaben · 2 Termine")
    }

    func testNotizAusDerWebAdresse() {
        XCTAssertEqual(Notiz(pfad: "/niwa/?thema=16"), .thema(16))
        XCTAssertEqual(Notiz(pfad: "/niwa/?begriff=3"), .begriff(3))
        XCTAssertEqual(Notiz(pfad: "/niwa/?lernfeld=5"), .lernfeld(5))
        XCTAssertNil(Notiz(pfad: "/niwa/"))
        XCTAssertNil(Notiz(pfad: "/niwa/?thema=x"))
        XCTAssertNil(Notiz(pfad: "/keiko/?thema=16"))  // dasselbe Thema, aber zum Üben: gehört dem anderen Bereich
        XCTAssertEqual([Notiz.thema(16), .begriff(3), .lernfeld(5)].map(\.adresse), ["themen/16", "begriffe/3", "lernfelder/5"])
    }
}
