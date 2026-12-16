import SwiftUI

/// Was im Bereich Üben über der Runde liegen kann.
enum UebenSeite: Hashable {
    case grundwissen(umgekehrt: Bool)
    case verlauf
}

/// Einstieg in den Bereich Üben (Reiter in Bereiche.swift): lädt die Runde zu den Filtern, die der Wegweiser bringt
/// (`/keiko/?thema=12`, `?modus=fehler`, `?muster=3`, `?teilaufgabe=7`), und zeigt Karte für Karte bis zum Abschluss.
/// Grundwissen, Verlauf und die anderen Runden stehen im Menü des Kopfs (`UebenKopf`).
struct UebenAnsicht: View {
    @Environment(Sitzung.self) private var sitzung
    @Environment(Wegweiser.self) private var wegweiser
    @State private var anlauf = Anlauf()
    @State private var pfad: [UebenSeite] = []

    /// Filter der Runde, geschrieben wie in der Adresse der Web-Oberfläche; `nr` lädt auch dasselbe Ziel noch einmal.
    private struct Anlauf: Equatable {
        var filter: [URLQueryItem] = []
        var nr = 0
    }

    /// Was der Server geliefert hat: `anlauf` sagt, zu welchem Ziel, `id` unterscheidet jedes Laden.
    private struct Geladen {
        let anlauf: Int
        let id = UUID()
        let runde: UebenRunde
    }

    var body: some View {
        NavigationStack(path: $pfad) {
            Laden(kennung: anlauf) { [anlauf] in
                Geladen(anlauf: anlauf.nr, runde: try await sitzung.hole("keiko/karte", abfrage: anlauf.filter))
            } inhalt: { geladen in
                // ein neues Ziel beginnt frisch; dasselbe noch einmal geladen (Laden lädt bei jedem Öffnen des Reiters) nicht
                UebenRundeAnsicht(sitzung: sitzung, geladen: geladen.runde, ladung: geladen.id).id(geladen.anlauf)
            }
            .navigationTitle("Üben")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: UebenSeite.self) { seite in
                switch seite {
                case .grundwissen(let umgekehrt): GrundwissenAnsicht(umgekehrt: umgekehrt)
                case .verlauf: VerlaufAnsicht()
                }
            }
        }
        .onChange(of: wegweiser.ziel, initial: true) { oeffnen() }
    }

    /// Ziel aus einem anderen Bereich, dem Menü oder einem Link: eine Runde (`/keiko/?modus=fehler`), `/keiko/grundwissen`
    /// (`?modus=umgekehrt`) oder `/keiko/verlauf`.
    private func oeffnen() {
        guard let ziel = wegweiser.abholen(.ueben) else { return }
        switch ziel.rest.first {
        case nil:
            pfad = []
            anlauf = Anlauf(filter: ziel.abfrage, nr: anlauf.nr + 1)
        case "grundwissen": pfad = [.grundwissen(umgekehrt: ziel.parameter["modus"] == "umgekehrt")]
        case "verlauf": pfad = [.verlauf]
        default: break  // andere Seiten unter /keiko/ gibt es in der App nicht
        }
    }
}

/// Kartenfluss einer geladenen Runde: Karte für Karte, am Ende der Abschluss.
struct UebenRundeAnsicht: View {
    private let geladen: UebenRunde
    private let ladung: UUID
    @State private var uebung: Uebung

    init(sitzung: Sitzung, geladen: UebenRunde, ladung: UUID) {
        self.geladen = geladen
        self.ladung = ladung
        _uebung = State(initialValue: Uebung(sitzung: sitzung, runde: geladen))
    }

    var body: some View {
        Group {
            if let karte = uebung.runde.karte {
                UebenKarteAnsicht(uebung: uebung, karte: karte).id(uebung.nr)
            } else if let abschluss = uebung.runde.abschluss {
                UebenAbschlussAnsicht(abschluss: abschluss, runde: uebung.runde.rundenname, rueckmeldung: uebung.runde.rueckmeldung)
            }
        }
        .onChange(of: ladung) { uebung.auffrischen(geladen) }
    }
}

/// Schmaler Kopf von Üben mit dem Namen der Runde. Er ist zugleich das Menü des Bereichs: Grundwissen, Verlauf und die
/// anderen Runden. Der Pfeil zeigt, dass er sich öffnen lässt; in der Leiste darüber bleiben nur die Knöpfe zur Karte.
struct UebenKopf: View {
    let runde: String
    @Environment(Wegweiser.self) private var wegweiser

    var body: some View {
        Menu {
            Button("Grundwissen", systemImage: "character.book.closed") { wegweiser.oeffne("/keiko/grundwissen") }
            Button("Verlauf", systemImage: "clock.arrow.circlepath") { wegweiser.oeffne("/keiko/verlauf") }
            Section("Runde") {
                Button("Weiterlernen", systemImage: "play") { wegweiser.oeffne("/keiko/") }
                Button("Fehlerkorb", systemImage: "tray") { wegweiser.oeffne("/keiko/?modus=fehler") }
                Button("Markierte", systemImage: "star") { wegweiser.oeffne("/keiko/?modus=markiert") }
                Button("Neue", systemImage: "sparkles") { wegweiser.oeffne("/keiko/?modus=neu") }
            }
        } label: {
            SakuKopf(bild: "keiko", kanji: "稽古", wort: "Üben", titel: runde, schmal: true) {
                Image(systemName: "chevron.down").font(.footnote.weight(.semibold)).accessibilityHidden(true)
            }
        }
        .buttonStyle(.zeile)
        .accessibilityLabel("Üben: \(runde)")
        .accessibilityHint("Öffnet das Menü mit Grundwissen, Verlauf und den anderen Runden.")
    }
}
