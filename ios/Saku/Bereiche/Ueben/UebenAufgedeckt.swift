import SwiftUI

/// Nach „Prüfen“ oder „Lösung zeigen“: Urteil des Servers oder Stichpunkt-Abgleich, der Lösungshinweis und die Bewertung.
struct UebenAufgedeckt: View {
    let pruefung: UebenPruefung?
    let loesung: UebenLoesung?
    /// Der Knopf (1, 2, 3), den Prüfung oder Abgleich nahelegen.
    let vorschlag: Int?
    let bewerten: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let pruefung { urteil(pruefung) }
            if let abgleich = loesung?.abgleich { Stichpunkte(abgleich: abgleich) }
            if let html = pruefung?.loesungHtml ?? loesung?.loesungHtml {
                Text("Lösungshinweis").etikett()
                InhaltAnsicht(html: html)
            }
            Text("Wie lief’s?").font(.ueberschrift)
            Bewertungsknoepfe(vorschlag: vorschlag, bewerten: bewerten)
        }
    }

    @ViewBuilder private func urteil(_ pruefung: UebenPruefung) -> some View {
        let (symbol, farbe) = [1: ("xmark.circle", Color.beni), 2: ("circle.lefthalf.filled", Color.yamabuki),
                               3: ("checkmark.circle", Color.matcha)][pruefung.ergebnis] ?? ("circle", Color.sumi)
        VStack(alignment: .leading, spacing: 4) {
            Label(pruefung.urteil, systemImage: symbol).font(.ueberschrift).foregroundStyle(farbe)
            if let punkte = pruefung.punkteText { Text(punkte).font(.footnote).foregroundStyle(Color.sumiMittel) }
        }
        // SQL: was vom erwarteten Ergebnis abweicht, darunter beide Ergebnisse
        ForEach(pruefung.hinweise, id: \.self) { Label($0, systemImage: "arrow.turn.down.right").font(.subheadline) }
        if let vergleich = pruefung.vergleichHtml { InhaltAnsicht(html: vergleich) }
    }
}

private extension UebenAufgedeckt {
    /// Stichpunkt-Abgleich des Servers (ohne KI): welche Punkte der Musterlösung in der eigenen Antwort stehen.
    struct Stichpunkte: View {
        let abgleich: UebenLoesung.Abgleich

        var body: some View {
            VStack(alignment: .leading, spacing: 8) {
                Text(abgleich.titel).font(.etikett).foregroundStyle(Color.ai)
                ForEach(Array(abgleich.punkte.enumerated()), id: \.offset) { _, punkt in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(punkt.erkannt ? "✓" : "·").fontWeight(.semibold).foregroundStyle(punkt.erkannt ? Color.matcha : Color.sumiMittel)
                            .frame(width: 16).accessibilityLabel(punkt.erkannt ? "erkannt" : "nicht erkannt")
                        Text(hervorgehoben(punkt)).foregroundStyle(punkt.erkannt ? Color.sumi : Color.sumiMittel)
                    }
                    .font(.footnote)
                }
                (Text(abgleich.vorschlagText).fontWeight(.semibold) + Text(" · " + abgleich.hinweis).foregroundStyle(Color.sumiMittel)).font(.footnote)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.washiHell, in: RoundedRectangle(cornerRadius: 6))
            .overlay(alignment: .leading) { Rectangle().fill(Color.ai).frame(width: 2) }
        }

        /// Getroffene Wörter fett und unterlegt, wie <mark> im Browser.
        private func hervorgehoben(_ punkt: UebenLoesung.Abgleich.Punkt) -> AttributedString {
            punkt.teile.reduce(into: AttributedString()) { text, teil in
                var stueck = AttributedString(teil.text)
                if teil.treffer {
                    stueck.font = .footnote.weight(.semibold)
                    stueck.backgroundColor = Color.yamabuki.opacity(0.3)
                }
                text += stueck
            }
        }
    }

    /// 1 Nicht gewusst, 2 Teilweise, 3 Gewusst als drei große Knöpfe; der vorgeschlagene ist gefüllt.
    struct Bewertungsknoepfe: View {
        let vorschlag: Int?
        let bewerten: (Int) -> Void
        @Environment(\.dynamicTypeSize) private var schriftgroesse

        var body: some View {
            // sehr große Schrift: untereinander statt drei schmaler Spalten
            let anordnung = schriftgroesse.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
            anordnung {
                ForEach([(1, "Nicht gewusst"), (2, "Teilweise"), (3, "Gewusst")], id: \.0) { ergebnis, text in
                    Button { bewerten(ergebnis) } label: {
                        VStack(spacing: 2) {
                            Text("\(ergebnis)").font(.title3.weight(.semibold)).monospacedDigit()
                            Text(text).font(.subheadline)
                        }
                        .frame(maxWidth: .infinity, minHeight: 48)
                    }
                    .buttonStyle(UebenKnopf(gefuellt: ergebnis == vorschlag))
                    .accessibilityLabel(text)
                    .accessibilityValue(ergebnis == vorschlag ? "vorgeschlagen" : "")
                }
            }
        }
    }
}
