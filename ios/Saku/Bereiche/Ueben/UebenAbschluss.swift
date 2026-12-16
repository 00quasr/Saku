import SwiftUI

/// Ende einer Runde: Tagesziel geschafft (お疲れ様), Runde geschafft oder nichts zu tun, und wie es weitergeht.
struct UebenAbschlussAnsicht: View {
    let abschluss: UebenAbschluss
    let rueckmeldung: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                if let rueckmeldung { Text(rueckmeldung).font(.subheadline).karte() }
                VStack(alignment: .leading, spacing: 8) {
                    // das Kanji nie allein: der deutsche Satz steht darunter
                    if abschluss.art == "tagesziel" {
                        Text("お疲れ様").font(.system(size: 40, weight: .semibold, design: .serif)).foregroundStyle(Color.shu).accessibilityHidden(true)
                    }
                    Text(abschluss.titel).font(.titel)
                    if let text = abschluss.text { Text(text).foregroundStyle(Color.sumiMittel) }
                }
                if !abschluss.sicherHeute.isEmpty {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Heute sicher geworden").etikett()
                        ForEach(abschluss.sicherHeute, id: \.pfad) { verweis in
                            HStack(spacing: 8) {
                                Statuspunkt(status: "gruen")
                                UebenVerweisKnopf(verweis: verweis)
                            }
                        }
                    }
                }
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text("\(abschluss.lernserie)").font(.zahlGross)
                    Text(abschluss.lernserieText).foregroundStyle(Color.sumiMittel)
                }
                .accessibilityElement(children: .combine)
                VStack(spacing: 8) {
                    ForEach(Array(abschluss.weiter.enumerated()), id: \.offset) { nr, verweis in
                        Weiter(verweis: verweis, gefuellt: nr == 0)
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: 760, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
    }

    private struct Weiter: View {
        let verweis: UebenVerweis
        let gefuellt: Bool
        @Environment(Wegweiser.self) private var wegweiser

        var body: some View {
            Button { wegweiser.oeffne(verweis.pfad) } label: { Text(verweis.titel).frame(maxWidth: .infinity) }
                .buttonStyle(UebenKnopf(gefuellt: gefuellt))
        }
    }
}
