import SwiftUI

/// Eine Station des Lernpfads: Einführung, Themen, der Sprung nach Üben, Rechentraining und der Mini-Test.
struct LernpfadStationAnsicht: View {
    let station: Int
    @Environment(Sitzung.self) private var sitzung

    var body: some View {
        Laden { try await sitzung.hole("michi/\(station)") as LernpfadStationInhalt } inhalt: { LernpfadStationSeite(inhalt: $0) }
            .navigationTitle("Station")
            .navigationBarTitleDisplayMode(.inline)
    }
}

private struct LernpfadStationSeite: View {
    let inhalt: LernpfadStationInhalt
    @Environment(Wegweiser.self) private var wegweiser

    private var station: LernpfadStation { inhalt.station }

    var body: some View {
        SakuSeite(titel: station.titel) {
            SakuKopf(bild: "michi", kanji: "道", wort: station.ort, titel: station.titel, schmal: true)
            stand
            if let hinweis = inhalt.gesperrtHinweis { SakuHinweis(hinweis) }
            if let html = inhalt.einfuehrungHtml {
                SakuAbschnitt("Einführung") { InhaltAnsicht(html: html) }.padding(.top, 8)
            }
            if !inhalt.themen.isEmpty { themen }
            if inhalt.ueben != nil || !inhalt.rechentraining.isEmpty { uebungen }
            miniTest
        }
    }

    /// Wachstumsstufe, Fortschritt und Stand in den Worten des Servers; die aktuelle Station in Zinnoberrot wie im Pfad.
    private var stand: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(station.stufeZeichen).font(.mincho(13, relativeTo: .footnote)).foregroundStyle(Color.sumi).accessibilityHidden(true)
            Text("\(station.stufeWort) · \(station.fortschritt) · \(Text(station.standText).foregroundStyle(station.aktuell ? Color.shu : Color.sumiMittel))")
                .kleinGedaempft()
        }
        .accessibilityElement(children: .combine)
    }

    /// Die Themen der Station; ein Tipp öffnet die Notiz im Bereich Themen.
    private var themen: some View {
        SakuAbschnitt("Themen") {
            SakuGruppe {
                ForEach(inhalt.themen) { thema in
                    Button { wegweiser.oeffne(thema.ziel) } label: { SakuZeile(thema.name) }
                        .buttonStyle(.zeile)
                        .accessibilityHint("Öffnet die Notiz in Themen.")
                }
            }
        }
        .padding(.top, 8)
    }

    private var uebungen: some View {
        SakuAbschnitt("Übungen") {
            SakuGruppe {
                if let ueben = inhalt.ueben {
                    Button { wegweiser.oeffne(ueben) } label: {
                        SakuZeile("Jetzt üben", text: "Die Teilaufgaben dieser Station.") { zeichen("稽") }
                    }
                    .buttonStyle(.zeile)
                }
                ForEach(inhalt.rechentraining, id: \.ziel) { art in
                    Button { wegweiser.oeffne(art.ziel) } label: {
                        SakuZeile("Rechentraining: \(art.titel)", text: art.stand) { zeichen("算") }
                    }
                    .buttonStyle(.zeile)
                }
            }
        }
        .padding(.top, 8)
    }

    /// Das Kanji des Bereichs, in den die Zeile führt; das deutsche Wort steht daneben.
    private func zeichen(_ kanji: String) -> some View {
        Text(kanji).font(.kanji).foregroundStyle(Color.sumi).frame(width: 24).accessibilityHidden(true)
    }

    private var miniTest: some View {
        let test = inhalt.miniTest
        return SakuAbschnitt("Mini-Test", fuss: test.hinweis) {
            Text(test.text)
            if let zuletzt = test.zuletzt { Text(zuletzt).kleinGedaempft() }
            // gesperrt: der Hinweis oben auf der Seite sagt, warum
            NavigationLink(value: LernpfadOrt.test(station.id)) {
                Text(test.laeuft ? "Mini-Test fortsetzen" : "Mini-Test starten").frame(maxWidth: .infinity)
            }
            .buttonStyle(SakuKnopf(gefuellt: true))
            .disabled(!test.offen)
        }
        .karte()
        .padding(.top, 8)
    }
}
