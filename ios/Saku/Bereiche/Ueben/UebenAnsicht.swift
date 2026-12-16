import SwiftUI

/// Einstieg in den Bereich Üben (Reiter in Bereiche.swift): lädt die Runde zu den Filtern, die der Wegweiser bringt
/// (`/keiko/?thema=12`, `?modus=fehler`, `?muster=3`, `?teilaufgabe=7`), und zeigt Karte für Karte bis zum Abschluss.
struct UebenAnsicht: View {
    @Environment(Sitzung.self) private var sitzung
    @Environment(Wegweiser.self) private var wegweiser
    @State private var anlauf = Anlauf()

    /// Filter der Runde, geschrieben wie in der Adresse der Web-Oberfläche; `nr` lädt auch dasselbe Ziel noch einmal.
    private struct Anlauf: Equatable {
        var filter: [String: String?] = [:]
        var nr = 0
    }

    /// Was der Server geliefert hat: `anlauf` sagt, zu welchem Ziel, `id` unterscheidet jedes Laden.
    private struct Geladen {
        let anlauf: Int
        let id = UUID()
        let runde: UebenRunde
    }

    var body: some View {
        NavigationStack {
            Laden(kennung: anlauf) { [anlauf] in
                Geladen(anlauf: anlauf.nr, runde: try await sitzung.hole("keiko/karte", anlauf.filter))
            } inhalt: { geladen in
                // ein neues Ziel beginnt frisch; dasselbe noch einmal geladen (Laden lädt bei jedem Öffnen des Reiters) nicht
                UebenRundeAnsicht(sitzung: sitzung, geladen: geladen.runde, ladung: geladen.id).id(geladen.anlauf)
            }
            .background(Color.washi)
            .navigationTitle("Üben")
            .navigationBarTitleDisplayMode(.inline)
        }
        .onChange(of: wegweiser.ziel, initial: true) {
            // Grundwissen und Verlauf (Ziele mit Rest) zeigt die App noch nicht
            if let ziel = wegweiser.abholen(.ueben), ziel.rest.isEmpty {
                anlauf = Anlauf(filter: ziel.parameter.mapValues { $0 }, nr: anlauf.nr + 1)
            }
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
                UebenAbschlussAnsicht(abschluss: abschluss, rueckmeldung: uebung.runde.rueckmeldung)
            }
        }
        .navigationTitle(uebung.runde.rundenname)
        .onChange(of: ladung) { uebung.auffrischen(geladen) }
    }
}
