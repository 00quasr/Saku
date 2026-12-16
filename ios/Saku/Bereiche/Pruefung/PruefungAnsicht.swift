import SwiftUI

/// Was im Bereich Prüfung auf der Übersicht liegen kann.
enum PruefungSeite: Hashable {
    /// Startseite eines Prüfungsbereichs oder des Schnelltests; `motto` ist der Satz hinter 頑張って.
    case start(Pruefung.Uebersicht.Bereich, motto: String)
    /// Eine Simulation: läuft sie, das Heft, sonst ihre Auswertung.
    case simulation(Int)
}

/// Einstieg in den Bereich Prüfung 試 (Reiter in Bereiche.swift): Übersicht mit Hochrechnung und Verlauf, von dort in die
/// Simulation und ihre Auswertung.
struct PruefungAnsicht: View {
    @Environment(Sitzung.self) private var sitzung
    @Environment(Wegweiser.self) private var wegweiser
    @State private var pfad: [PruefungSeite] = []
    /// Zählt hoch, wenn man zur Übersicht zurückkommt: laufende Simulation, Verlauf und Hochrechnung haben sich geändert.
    @State private var stand = 0

    var body: some View {
        NavigationStack(path: $pfad) {
            Laden(kennung: stand) {
                try await sitzung.hole("shiken") as Pruefung.Uebersicht
            } inhalt: { uebersicht in
                PruefungUebersicht(geladen: uebersicht)
            }
            .navigationTitle("Prüfung")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: PruefungSeite.self) { seite in
                switch seite {
                case .start(let bereich, let motto): PruefungStart(bereich: bereich, motto: motto) { pfad = [.simulation($0)] }
                case .simulation(let id): PruefungLaufAnsicht(id: id)
                }
            }
        }
        .onChange(of: wegweiser.ziel, initial: true) { oeffnen() }
        .onChange(of: pfad) { if pfad.isEmpty { stand += 1 } }
    }

    /// Ziel aus einem anderen Bereich oder einem Link: `/shiken/`, `/shiken/3`, `/shiken/3/auswertung`.
    private func oeffnen() {
        guard let ziel = wegweiser.abholen(.pruefung) else { return }
        // das Fachgespräch (/shiken/fachgespraech) gibt es in der App noch nicht: die Übersicht
        pfad = ziel.rest.first.flatMap { Int($0) }.map { [.simulation($0)] } ?? []
    }
}

/// Startseite vor einer Simulation: was kommt, und erst der Knopf startet die Uhr.
struct PruefungStart: View {
    let bereich: Pruefung.Uebersicht.Bereich
    let motto: String
    /// Die Simulation ist angelegt (oder es lief schon eine): dorthin.
    let oeffnen: (Int) -> Void
    @Environment(Sitzung.self) private var sitzung
    @State private var laeuft = false
    @State private var meldung: String?

    var body: some View {
        SakuSeite(titel: bereich.etikett) {
            // das Deckblatt vor der Prüfung: der große Kopf, nicht der Streifen einer Unterseite
            SakuKopf(bild: "shiken", kanji: "試", wort: bereich.etikett, titel: bereich.name) {
                Text(bereich.eckdaten).font(.subheadline).monospacedDigit().opacity(0.85)
            }
            if let hinweis = bereich.hinweis { Text(hinweis) }
            // das Japanische steht nie allein: die Übersetzung folgt im selben Satz
            Text("\(Text("頑張って").font(.ueberschrift)) · \(motto)").accessibilityLabel(motto).padding(.top, 8)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            SakuLeiste {
                if let meldung { SakuHinweis(meldung, art: .fehler) }
                Button(action: starten) {
                    Group { if laeuft { ProgressView().tint(Color.sumiMittel) } else { Text("Simulation starten") } }.frame(maxWidth: .infinity)
                }
                .buttonStyle(SakuKnopf(gefuellt: true))
                .disabled(laeuft)
            }
        }
    }

    private func starten() {
        laeuft = true
        Task {
            defer { laeuft = false }
            do {
                let stand: Pruefung.Stand = try await sitzung.sende("shiken/neu", Pruefung.Start(bereich: bereich.bereich))
                oeffnen(stand.id)
            } catch {
                if !abgebrochen(error) { meldung = fehlertext(error) }
            }
        }
    }
}
