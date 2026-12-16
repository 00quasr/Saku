import SwiftUI

/// Eine Simulation vom Heft bis zur Auswertung: der Stand des Servers, die Eingaben dazu und die Uhr. Alle Aufrufe stehen
/// hier; zusammengestellt, gespeichert und ausgewertet wird auf dem Server (docs/API.md).
@MainActor @Observable
final class PruefungLauf {
    private let sitzung: Sitzung
    private(set) var stand: Pruefung.Stand
    /// Eingaben je Teilaufgabe, solange die Simulation läuft.
    var werte: [Int: AntwortWert] = [:]
    /// Punkte je Teilaufgabe, wie eingetippt, solange die Auswertung offen ist.
    var punkte: [Int: String] = [:]
    /// Ende der Prüfungszeit, gestellt nach der Uhr des Servers: bei jedem Laden und Speichern neu.
    private(set) var ende = Date.distantFuture
    /// „Gespeichert um 12:03“
    private(set) var gespeichert: String?
    private(set) var fehler: String?
    private(set) var laeuft = false
    /// Was der Server schon hat: nur Änderungen werden gespeichert.
    private var gesichert: [Int: AntwortWert] = [:]

    init(sitzung: Sitzung, stand: Pruefung.Stand) {
        self.sitzung = sitzung
        self.stand = stand
        zeige(stand)
    }

    private var pfad: String { "shiken/\(stand.id)" }

    /// Teilaufgaben, bei denen noch keine Punkte eingetragen sind.
    var ohnePunkte: Int {
        stand.auswertung?.teilaufgaben.filter { (punkte[$0.id] ?? "").trimmingCharacters(in: .whitespaces).isEmpty }.count ?? 0
    }

    /// Frisch vom Server (Reiter wieder geöffnet, zum Neuladen gezogen): Eingaben und eingetippte Punkte bleiben, nur die Uhr
    /// wird nachgestellt. Ist die Zeit inzwischen um, gehen die letzten Eingaben mit der Abgabe noch mit.
    func auffrischen(_ neu: Pruefung.Stand) {
        if stand.simulation != nil {
            if let heft = neu.simulation { stelle(rest: heft.rest) } else { Task { await abgeben() } }
        } else if neu.auswertung?.fertig == true, stand.auswertung?.fertig != true {
            zeige(neu)  // inzwischen woanders ausgewertet
        }
    }

    private func zeige(_ neu: Pruefung.Stand) {
        stand = neu
        if let heft = neu.simulation {
            werte = Dictionary(heft.teile.map { ($0.id, $0.eingabe.wert) }, uniquingKeysWith: { $1 })
            gesichert = werte
            stelle(rest: heft.rest)
        }
        if let auswertung = neu.auswertung, !auswertung.fertig {
            punkte = Dictionary(auswertung.teilaufgaben.map { ($0.id, $0.vorbelegt ?? "") }, uniquingKeysWith: { $1 })
        }
    }

    private func stelle(rest: Int) {
        ende = Date().addingTimeInterval(Double(rest))
    }

    /// Zwischenspeichern, wenn sich etwas geändert hat (`immer`: auch sonst, um die Uhr nachzustellen).
    func speichern(immer: Bool = false) async {
        guard stand.simulation != nil, !laeuft, immer || werte != gesichert else { return }
        let jetzt = werte
        do {
            let antwort: Pruefung.Gespeichert = try await sitzung.sende("\(pfad)/speichern", Pruefung.Antworten(jetzt))
            (gesichert, gespeichert, fehler) = (jetzt, antwort.meldung, nil)
            stelle(rest: antwort.rest)
        } catch {
            if !abgebrochen(error) { fehler = fehlertext(error) }
        }
    }

    /// Abgeben, auch wenn die Zeit um ist: die Eingaben gehen mit, zurück kommt die Auswertung.
    func abgeben() async {
        guard stand.simulation != nil else { return }
        await aufruf { zeige(try await sitzung.sende("\(pfad)/abgeben", Pruefung.Antworten(werte))) }
        if let ergebnis = stand.auswertung?.ergebnis { AccessibilityNotification.Announcement(ergebnis.satz).post() }
    }

    /// Die vergebenen Punkte abschicken. Nur einmal: danach stehen Note und Stempel fest.
    func auswerten() async {
        guard stand.auswertung?.fertig == false else { return }
        await aufruf { zeige(try await sitzung.sende("\(pfad)/auswertung", Pruefung.Punkte(punkte))) }
        if let ergebnis = stand.auswertung?.ergebnis { AccessibilityNotification.Announcement(ergebnis.satz).post() }
    }

    /// Ein Aufruf zur Zeit; hat es nicht geklappt, steht der Satz in `fehler`.
    private func aufruf(_ arbeit: () async throws -> Void) async {
        guard !laeuft else { return }
        laeuft = true
        defer { laeuft = false }
        do {
            try await arbeit()
            fehler = nil
        } catch {
            if !abgebrochen(error) { fehler = fehlertext(error) }
        }
    }
}

/// Lädt eine Simulation und zeigt, was gerade dran ist: das Heft mit Uhr oder die Auswertung.
struct PruefungLaufAnsicht: View {
    let id: Int
    @Environment(Sitzung.self) private var sitzung

    var body: some View {
        Laden(kennung: id) {
            try await sitzung.hole("shiken/\(id)") as Pruefung.Stand
        } inhalt: { stand in
            Inhalt(sitzung: sitzung, geladen: stand)
        }
        .background(Color.washi)
        .navigationTitle("Simulation")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// Laden lädt bei jedem Öffnen des Reiters neu: der Lauf bleibt und frischt sich nur auf, sonst gingen Eingaben verloren.
    private struct Inhalt: View {
        let geladen: Pruefung.Stand
        @State private var lauf: PruefungLauf

        init(sitzung: Sitzung, geladen: Pruefung.Stand) {
            self.geladen = geladen
            _lauf = State(initialValue: PruefungLauf(sitzung: sitzung, stand: geladen))
        }

        var body: some View {
            Group {
                if let heft = lauf.stand.simulation {
                    PruefungHeft(lauf: lauf, heft: heft)
                } else if let auswertung = lauf.stand.auswertung {
                    PruefungAuswertung(lauf: lauf, auswertung: auswertung)
                }
            }
            .navigationTitle(lauf.stand.bereich)
            .onChange(of: geladen) { lauf.auffrischen(geladen) }
        }
    }
}
