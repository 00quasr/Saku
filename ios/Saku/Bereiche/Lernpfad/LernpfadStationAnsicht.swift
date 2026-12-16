import SwiftUI

/// Eine Station des Lernpfads: Einführung, Themen, der Sprung nach Üben, Rechentraining und der Mini-Test.
struct LernpfadStationAnsicht: View {
    let station: Int
    @Environment(Sitzung.self) private var sitzung

    var body: some View {
        Laden { try await sitzung.hole("michi/\(station)") as LernpfadStationInhalt } inhalt: { LernpfadStationSeite(inhalt: $0) }
            .background(Color.washi)
            .navigationTitle("Station")
            .navigationBarTitleDisplayMode(.inline)
    }
}

private struct LernpfadStationSeite: View {
    let inhalt: LernpfadStationInhalt
    @Environment(Wegweiser.self) private var wegweiser

    private var station: LernpfadStation { inhalt.station }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                kopf
                if let hinweis = inhalt.gesperrtHinweis { Text(hinweis).font(.subheadline).karte() }
                if let html = inhalt.einfuehrungHtml {
                    LernpfadAbschnitt(titel: "Einführung") { InhaltAnsicht(html: html) }
                }
                if !inhalt.themen.isEmpty { themen }
                if inhalt.ueben != nil || !inhalt.rechentraining.isEmpty { uebungen }
                miniTest
            }
            .padding(16)
            .frame(maxWidth: 760, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
    }

    private var kopf: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("道").font(.system(.title3, design: .serif)).foregroundStyle(Color.sumi).accessibilityHidden(true)
                Text(station.ort).etikett()
            }
            Text(station.titel).font(.titel).foregroundStyle(Color.sumi)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(station.stufeZeichen).font(.system(.footnote, design: .serif)).foregroundStyle(Color.sumi).accessibilityHidden(true)
                Text("\(station.stufeWort) · \(station.fortschritt) · \(station.standText)").monospacedDigit()
            }
            .font(.footnote)
            .foregroundStyle(Color.sumiMittel)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    /// Die Themen der Station; ein Tipp öffnet die Notiz im Bereich Themen.
    private var themen: some View {
        LernpfadAbschnitt(titel: "Themen") {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(inhalt.themen) { thema in
                    Button { wegweiser.oeffne(thema.ziel) } label: {
                        Label(thema.name, systemImage: "leaf").frame(minHeight: 44, alignment: .leading).contentShape(Rectangle())
                    }
                }
            }
        }
    }

    private var uebungen: some View {
        LernpfadAbschnitt(titel: "Übungen") {
            if let ueben = inhalt.ueben {
                Button("Jetzt üben") { wegweiser.oeffne(ueben) }.buttonStyle(SakuKnopf())
            }
            ForEach(inhalt.rechentraining, id: \.ziel) { art in
                Button { wegweiser.oeffne(art.ziel) } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("算").font(.system(.body, design: .serif)).foregroundStyle(Color.shu).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Rechentraining: \(art.titel)").multilineTextAlignment(.leading)
                            Text(art.stand).font(.footnote).monospacedDigit().foregroundStyle(Color.sumiMittel)
                        }
                    }
                    .frame(minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                }
            }
        }
    }

    private var miniTest: some View {
        let test = inhalt.miniTest
        return LernpfadAbschnitt(titel: "Mini-Test") {
            Text(test.text)
            if let zuletzt = test.zuletzt { Text(zuletzt).font(.footnote).monospacedDigit().foregroundStyle(Color.sumiMittel) }
            Text(test.hinweis).font(.footnote).foregroundStyle(Color.sumiMittel)
            // gesperrt: der Hinweis oben auf der Seite sagt, warum
            NavigationLink(value: LernpfadOrt.test(station.id)) {
                Text(test.laeuft ? "Mini-Test fortsetzen" : "Mini-Test starten").frame(maxWidth: .infinity)
            }
            .buttonStyle(SakuKnopf(gefuellt: true))
            .disabled(!test.offen)
        }
    }
}

/// Abschnitt einer Seite im Lernpfad: Überschrift, darunter der Inhalt.
struct LernpfadAbschnitt<Inhalt: View>: View {
    let titel: String
    @ViewBuilder let inhalt: Inhalt

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(titel).font(.ueberschrift).foregroundStyle(Color.sumi).accessibilityAddTraits(.isHeader)
            inhalt
        }
    }
}
