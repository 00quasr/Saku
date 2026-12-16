import SwiftUI

/// Ende einer Runde: Tagesziel geschafft (お疲れ様), Runde geschafft oder nichts zu tun, und wie es weitergeht.
struct UebenAbschlussAnsicht: View {
    let abschluss: UebenAbschluss
    let runde: String
    let rueckmeldung: String?
    @Environment(Wegweiser.self) private var wegweiser

    private var tagesziel: Bool { abschluss.art == "tagesziel" }

    var body: some View {
        SakuSeite(titel: runde) {
            if tagesziel {
                // Belohnung: das Bild der Blüte und der japanische Dank für getane Arbeit; der deutsche Satz steht darunter
                SakuKopf(bild: "mankai", kanji: "稽古", wort: "Üben") {
                    Text("お疲れ様").font(.mincho(40, relativeTo: .largeTitle)).accessibilityHidden(true)
                    Text(abschluss.titel).font(.titel).accessibilityAddTraits(.isHeader)
                    if let text = abschluss.text { Text(text).opacity(0.85) }
                }
            } else {
                UebenKopf(runde: runde)
                VStack(alignment: .leading, spacing: 8) {
                    Text(abschluss.titel).font(.titel).accessibilityAddTraits(.isHeader)
                    if let text = abschluss.text { Text(text).foregroundStyle(Color.sumiMittel) }
                }
                .padding(.vertical, 8)
            }
            if let rueckmeldung { SakuHinweis(rueckmeldung) }
            SakuAbschnitt("Lernserie", kanji: "連") {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(abschluss.lernserie)").font(.zahl)
                    Text(abschluss.lernserieText)
                }
                .accessibilityElement(children: .combine)
            }
            .karte()
            if !abschluss.sicherHeute.isEmpty {
                SakuAbschnitt("Heute sicher geworden", kanji: "花") {
                    SakuGruppe {
                        ForEach(abschluss.sicherHeute, id: \.pfad) { verweis in
                            Button { wegweiser.oeffne(verweis.pfad) } label: {
                                SakuZeile(verweis.titel) { Statuspunkt(status: "gruen") }
                            }
                            .buttonStyle(.zeile)
                        }
                    }
                }
                .padding(.top, 8)
            }
            VStack(spacing: 8) {
                ForEach(Array(abschluss.weiter.enumerated()), id: \.offset) { nr, verweis in
                    Button { wegweiser.oeffne(verweis.pfad) } label: { Text(verweis.titel).monospacedDigit().frame(maxWidth: .infinity) }
                        .buttonStyle(SakuKnopf(gefuellt: nr == 0))
                }
            }
            .frame(maxWidth: 420)
            .padding(.top, 8)
            Button("Verlauf ansehen") { wegweiser.oeffne("/keiko/verlauf") }.buttonStyle(.verweis).font(.footnote)
        }
    }
}
