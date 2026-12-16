import SwiftUI

/// Eine Runde im Kartenfluss: die Karte, die Eingabe dazu und was der Server geantwortet hat. Alle Aufrufe von Üben
/// stehen hier; gerechnet und formuliert wird auf dem Server (docs/API.md).
@MainActor @Observable
final class Uebung {
    private let sitzung: Sitzung
    private(set) var runde: UebenRunde
    /// Zählt die gezeigten Karten: jede beginnt oben und mit frischen Ansichten (`.id`).
    private(set) var nr = 0
    var wert = AntwortWert()
    private(set) var markiert = false
    private(set) var loesung: UebenLoesung?
    private(set) var pruefung: UebenPruefung?
    /// SQL-Sandbox: Ergebnis oder Beispieldaten als Dokument, oder warum die Anweisung nicht läuft.
    private(set) var sqlErgebnis: String?
    private(set) var sqlFehler: String?
    private(set) var laeuft = false
    private(set) var fehler: String?

    init(sitzung: Sitzung, runde: UebenRunde) {
        self.sitzung = sitzung
        self.runde = runde
        zeige(runde)
    }

    private var id: Int? { runde.karte?.teilaufgabe.id }
    var aufgedeckt: Bool { loesung != nil || pruefung != nil }
    /// Der Knopf (1, 2, 3), den die Prüfung oder der Stichpunkt-Abgleich nahelegt.
    var vorschlag: Int? { pruefung?.ergebnis ?? loesung?.abgleich?.vorschlag }
    var zurueckMoeglich: Bool { !runde.zustand.runde.isEmpty }

    /// Frisch vom Server (Reiter wieder geöffnet, zum Neuladen gezogen): Eine offene Karte bleibt, sonst ginge die Eingabe
    /// verloren, und eine eben geschaffte Runde beginnt nicht von selbst neu. Ein Abschluss zeigt aber den neuen Stand,
    /// und wo beim Öffnen nichts anstand, erscheint, was inzwischen fällig ist.
    func auffrischen(_ neu: UebenRunde) {
        if runde.karte == nil, neu.karte == nil || runde.zustand.runde.isEmpty { zeige(neu) }
    }

    private func zeige(_ neu: UebenRunde) {
        runde = neu
        nr += 1
        wert = neu.karte.map { AntwortWert(fuer: $0.teilaufgabe.antwort) } ?? AntwortWert()
        markiert = neu.karte?.markiert ?? false
        (loesung, pruefung, sqlErgebnis, sqlFehler) = (nil, nil, nil, nil)
    }

    /// Ein Aufruf zur Zeit; gibt den Satz für die Anzeige zurück, wenn es nicht geklappt hat.
    private func aufruf(_ arbeit: () async throws -> Void) async -> String? {
        guard !laeuft else { return nil }
        laeuft = true
        defer { laeuft = false }
        do {
            try await arbeit()
            return nil
        } catch {
            return abgebrochen(error) ? nil : fehlertext(error)
        }
    }

    func loesungZeigen() async {
        guard let id else { return }
        // im Rumpf, nicht in der Adresse: eine lange Antwort passt dort nicht hinein
        fehler = await aufruf { loesung = try await sitzung.sende("keiko/\(id)/loesung", ["antwort": wert.text]) as UebenLoesung }
    }

    func pruefen() async {
        guard let id else { return }
        fehler = await aufruf { pruefung = try await sitzung.sende("keiko/\(id)/pruefen", ["eingabe": wert]) as UebenPruefung }
    }

    /// 1 nicht gewusst, 2 teilweise, 3 gewusst; weiter mit der nächsten Karte.
    func bewerten(_ ergebnis: Int) async {
        guard let id else { return }
        // nach dem Prüfen geht die Zusammenfassung in den Verlauf, die Punkte nur mit dem übernommenen Vorschlag (im Web: ↵)
        let schritt = UebenSchritt(zustand: runde.zustand, ergebnis: ergebnis, punkte: pruefung?.ergebnis == ergebnis ? pruefung?.punkte : nil,
                                   antwort: pruefung?.zusammenfassung ?? wert.text)
        fehler = await aufruf { zeige(try await sitzung.sende("keiko/\(id)/bewerten", schritt)) }
    }

    /// Den Vorschlag von Sensei übernehmen („Prüfen“ an der Karte): Seine Punkte zählen, und im Verlauf steht, dass die
    /// Bewertung von ihm kommt (im Web: „Übernehmen“).
    func uebernehmen(_ bewertung: SenseiBewertung) async {
        guard let id else { return }
        let schritt = SenseiUebernahme(zustand: runde.zustand, ergebnis: bewertung.vorschlag, punkte: bewertung.punkte, antwort: wert.text)
        fehler = await aufruf { zeige(try await sitzung.sende("keiko/\(id)/bewerten", schritt)) }
    }

    func ueberspringen() async {
        guard let id else { return }
        fehler = await aufruf { zeige(try await sitzung.sende("keiko/\(id)/ueberspringen", UebenSchritt(zustand: runde.zustand))) }
    }

    /// Die vorige Karte noch einmal; ihre Bewertung von eben nimmt der Server zurück.
    func zurueck() async {
        fehler = await aufruf { zeige(try await sitzung.sende("keiko/zurueck", UebenSchritt(zustand: runde.zustand))) }
    }

    func markieren() async {
        guard let id else { return }
        fehler = await aufruf { markiert = try await (sitzung.sende("keiko/\(id)/markieren") as UebenMarkiert).markiert }
    }

    func sqlAusfuehren() async {
        guard let id else { return }
        sqlFehler = await aufruf {
            sqlErgebnis = nil
            sqlErgebnis = try await (sitzung.sende("keiko/\(id)/sql", ["antwort": wert.text]) as UebenSqlErgebnis).ergebnisHtml
        }
    }

    func sqlTabellen() async {
        guard let id else { return }
        sqlFehler = await aufruf { sqlErgebnis = try await (sitzung.hole("keiko/\(id)/tabellen") as UebenSqlErgebnis).ergebnisHtml }
    }
}
