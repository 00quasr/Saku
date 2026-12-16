import SwiftUI

/// Einstieg in den Bereich Lernpfad (Reiter in Bereiche.swift): der Pfad als Trittsteine, im Stapel darüber die Station und
/// ihr Mini-Test. Ziele kommen geschrieben wie in der Web-Oberfläche: /michi/3 öffnet die Station, /michi/3/test ihren Mini-Test.
struct LernpfadAnsicht: View {
    @Environment(Sitzung.self) private var sitzung
    @Environment(Wegweiser.self) private var wegweiser
    @State private var weg: [LernpfadOrt] = []

    var body: some View {
        NavigationStack(path: $weg) {
            Laden { try await sitzung.hole("michi") as Lernpfad } inhalt: { LernpfadTrittsteine(pfad: $0) }
                .navigationTitle("Lernpfad")
                .navigationBarTitleDisplayMode(.inline)
                .navigationDestination(for: LernpfadOrt.self) { ort in
                    switch ort {
                    case .station(let id): LernpfadStationAnsicht(station: id)
                    case .test(let id): LernpfadTestAnsicht(station: id)
                    }
                }
        }
        .onChange(of: wegweiser.ziel, initial: true) {
            // auch aus dem Bereich selbst: „Weiter zu …“ und „Zum Lernpfad“ nach einem Mini-Test
            if let ziel = wegweiser.abholen(.lernpfad) { weg = LernpfadOrt.weg(ziel) }
        }
    }
}

/// Der Pfad: je Station ein Trittstein an einer senkrechten Linie; ohne Stationen der Satz des Servers, warum.
private struct LernpfadTrittsteine: View {
    let pfad: Lernpfad

    var body: some View {
        if let leer = pfad.leer {
            SakuLeer("Noch kein Lernpfad.", text: leer, kanji: "道")
        } else {
            SakuSeite(titel: "Lernpfad") {
                SakuKopf(bild: "michi", kanji: "道", wort: "Lernpfad", titel: pfad.stand ?? "Dein Weg")
                VStack(spacing: 0) {
                    ForEach(Array(pfad.stationen.enumerated()), id: \.element.id) { nr, station in
                        NavigationLink(value: LernpfadOrt.station(station.id)) {
                            LernpfadTrittstein(station: station, nr: nr, davor: nr > 0 ? pfad.stationen[nr - 1] : nil,
                                               letzte: nr == pfad.stationen.count - 1)
                        }
                        .buttonStyle(.zeile)
                    }
                }
            }
        }
    }
}
