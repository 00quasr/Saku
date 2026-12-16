import SwiftUI

/// Rechen-Sprint: ein paar Aufgaben gegen die Uhr; bei der Abgabe (oder wenn die Zeit um ist) Punkte, Note und Rechenwege.
/// Das Heft selbst ist die `RechenheftAnsicht`, wie in der Probeprüfung.
struct RechensprintAnsicht: View {
    @Environment(Sitzung.self) private var sitzung
    @State private var sprint: Rechnen.Sprint?
    /// Die Uhr läuft auf dem Gerät, ab dem Moment, in dem die Aufgaben da sind; die Dauer misst der Server.
    @State private var ende = Date.distantFuture
    /// Je Aufgabe die Eingaben nach Feldname.
    @State private var eingaben: [[String: String]] = []
    @State private var ergebnis: Rechnen.Sprintergebnis?
    /// Warum ein neuer Sprint nicht kam.
    @State private var meldung: String?
    @State private var abgabeFehler: String?
    @State private var laeuft = false

    var body: some View {
        Group {
            if let sprint {
                RechenheftAnsicht(titel: "Rechen-Sprint", eintraege: eintraege(sprint), ende: ende, minuten: sprint.minuten, eingaben: $eingaben,
                                  ergebnis: ergebnis, laeuft: laeuft, abgabeFehler: $abgabeFehler, gleichLos: true,
                                  // der Sprint liegt nur auf dem Gerät: wer zurückgeht, verliert ihn
                                  zurueck: RechenheftNachfrage(titel: "Sprint verwerfen?", text: "Deine Eingaben sind dann weg, der Sprint zählt nicht.",
                                                               knopf: "Verwerfen", verwirft: true),
                                  abgeben: abgeben) {
                    EmptyView()
                } danach: {
                    if let meldung { SakuHinweis(meldung, art: .fehler) }
                    RechenKnopf(titel: "Neuer Sprint", laeuft: laeuft, aktion: starten)
                }
            } else {
                Laden {
                    try await sitzung.hole("rechnen/sprint") as Rechnen.SprintEckdaten
                } inhalt: { eckdaten in
                    start(eckdaten)
                }
            }
        }
        .navigationTitle("Rechen-Sprint")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func eintraege(_ sprint: Rechnen.Sprint) -> [RechenheftEintrag] {
        sprint.aufgaben.enumerated().map { nummer, aufgabe in
            RechenheftEintrag(kopf: "Aufgabe \(nummer + 1)", zeile: "\(sprint.punkte) Punkte", aufgabe: aufgabe)
        }
    }

    private func start(_ eckdaten: Rechnen.SprintEckdaten) -> some View {
        SakuSeite(titel: "Rechen-Sprint") {
            SakuKopf(bild: "keiko", kanji: "算", wort: "Rechnen", titel: "Rechen-Sprint", schmal: true)
            Text("\(eckdaten.anzahl) Aufgaben, \(eckdaten.minuten) Minuten.").font(.ueberschrift).monospacedDigit().padding(.top, 8)
            Text("Gemischt aus den Arten deiner Prüfung, je nach Lernpfad. SQL und eigener Pseudocode sind nicht dabei, die brauchen Ausführen und mehr Zeit. Was zuletzt oft falsch war, kommt häufiger.")
            Text("Jede Aufgabe bringt \(eckdaten.punkte) Punkte, anteilig nach richtig gelösten Feldern, zusammen \(eckdaten.anzahl * eckdaten.punkte) wie in der Prüfung. Am Ende stehen Punkte, Note nach dem IHK-Schlüssel und zu jeder Aufgabe der Rechenweg. Läuft die Zeit ab, gibt Saku selbst ab.")
                .font(.subheadline).foregroundStyle(Color.sumiMittel)
            if let meldung { SakuHinweis(meldung, art: .fehler) }
            RechenKnopf(titel: "Sprint starten", laeuft: laeuft, aktion: starten)
        }
    }

    private func starten() {
        laeuft = true
        Task {
            defer { laeuft = false }
            do {
                let neu: Rechnen.Sprint = try await sitzung.hole("rechnen/sprint/neu")
                (eingaben, ergebnis, meldung, abgabeFehler) = (Array(repeating: [:], count: neu.aufgaben.count), nil, nil, nil)
                ende = Date().addingTimeInterval(Double(neu.minuten * 60))
                sprint = neu
            } catch {
                if !abgebrochen(error) { meldung = fehlertext(error) }
            }
        }
    }

    private func abgeben() {
        guard let sprint, ergebnis == nil, !laeuft else { return }
        sakuTastaturSchliessen()
        laeuft = true
        Task {
            defer { laeuft = false }
            do {
                let neu: Rechnen.Sprintergebnis = try await sitzung.sende("rechnen/sprint/abgeben", sprint.abgabe(eingaben))
                abgabeFehler = nil
                ergebnis = neu
                AccessibilityNotification.Announcement("\(neu.punkteText). \(neu.noteText)").post()
            } catch {
                if !abgebrochen(error) { abgabeFehler = fehlertext(error) }
            }
        }
    }
}
