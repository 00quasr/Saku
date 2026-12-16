import SwiftUI

/// Restzeit über einem Heft (Simulation, Sprint, Probeprüfung): links, was zuletzt gespeichert wurde, rechts die Zeit, darunter
/// brennt eine feine Linie ab. Die Uhr läuft auf dem Gerät bis `ende`. Wird es knapp, wechseln Zeichen und Farbe.
/// Wie die Leisten von iOS wächst sie nur bis zur ersten Stufe der Bedienungshilfen: sonst verdeckte sie das Heft.
/// `.safeAreaInset(edge: .top, spacing: 0) { SakuUhr(ende: ende, dauer: 900) }`
struct SakuUhr: View {
    let ende: Date
    let dauer: TimeInterval
    /// Ab so vielen Sekunden Rest ist es knapp.
    var knappAb: TimeInterval = 60
    /// „Gespeichert um 12:34“
    var stand: String?
    /// Statt des Stands, wenn das Speichern nicht geklappt hat.
    var fehler: String?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { takt in
            let rest = min(max(0, ende.timeIntervalSince(takt.date)), dauer)
            let sekunden = Int(rest.rounded(.up))
            let knapp = rest < knappAb
            VStack(spacing: 0) {
                // bei großer Schrift steht der Stand unter der Zeit statt abgeschnitten daneben
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        meldung.lineLimit(1)
                        Spacer(minLength: 0)
                        zeit(sekunden, knapp)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        zeit(sekunden, knapp)
                        meldung
                    }
                }
                .padding(.horizontal, SakuMass.rand).padding(.vertical, 8)
                .frame(maxWidth: SakuMass.lesebreite, alignment: .leading)
                .frame(maxWidth: .infinity)
                SakuFortschritt(anteil: dauer > 0 ? rest / dauer : 0, farbe: knapp ? .beni : .sumi).accessibilityHidden(true)
            }
            .background(Color.washi)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        }
    }

    @ViewBuilder private var meldung: some View {
        if let fehler {
            Label(fehler, systemImage: "exclamationmark.circle").font(.footnote).foregroundStyle(Color.beni)
        } else if let stand {
            Text(stand).kleinGedaempft()
        }
    }

    private func zeit(_ sekunden: Int, _ knapp: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("Restzeit").etikett()
            Label(String(format: "%d:%02d", sekunden / 60, sekunden % 60), systemImage: knapp ? "exclamationmark.circle" : "timer")
                .font(.headline.monospacedDigit())
                .foregroundStyle(knapp ? Color.beni : Color.sumi)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Restzeit")
        .accessibilityValue("\(sekunden / 60) Minuten, \(sekunden % 60) Sekunden")
        .accessibilityAddTraits(.updatesFrequently)
    }
}
