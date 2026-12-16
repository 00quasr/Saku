import SwiftUI

/// Nach „Prüfen“ oder „Lösung zeigen“: Urteil des Servers oder Stichpunkt-Abgleich, der Lösungshinweis und die Bewertung.
struct UebenAufgedeckt: View {
    let pruefung: UebenPruefung?
    let loesung: UebenLoesung?
    /// Der Knopf (1, 2, 3), den Prüfung oder Abgleich nahelegen.
    let vorschlag: Int?
    let bewerten: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: SakuMass.rand) {
            if let pruefung { urteil(pruefung) }
            if let abgleich = loesung?.abgleich { Stichpunkte(abgleich: abgleich) }
            if let html = pruefung?.loesungHtml ?? loesung?.loesungHtml {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Lösungshinweis").etikett().accessibilityAddTraits(.isHeader)
                    InhaltAnsicht(html: html).karte()
                }
            }
            VStack(alignment: .leading, spacing: 12) {
                Text("Wie lief’s?").font(.ueberschrift).accessibilityAddTraits(.isHeader)
                SakuBewertung(vorschlag: vorschlag, bewerten: bewerten)
            }
            .padding(.top, 8)
        }
    }

    @ViewBuilder private func urteil(_ pruefung: UebenPruefung) -> some View {
        // Zeichen und Wort tragen das Urteil, die Farbe begleitet nur
        let (symbol, farbe) = [1: ("xmark.circle", Color.beni), 2: ("circle.lefthalf.filled", Color.yamabukiText),
                               3: ("checkmark.circle", Color.matcha)][pruefung.ergebnis] ?? ("circle", Color.sumi)
        VStack(alignment: .leading, spacing: 4) {
            Label(pruefung.urteil, systemImage: symbol).font(.ueberschrift).foregroundStyle(farbe).accessibilityAddTraits(.isHeader)
            if let punkte = pruefung.punkteText { Text(punkte).kleinGedaempft() }
        }
        // SQL: was vom erwarteten Ergebnis abweicht, darunter beide Ergebnisse
        if !pruefung.hinweise.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(pruefung.hinweise, id: \.self) { hinweis in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("·").fontWeight(.semibold).foregroundStyle(Color.sumiMittel).frame(width: 16).accessibilityHidden(true)
                        Text(hinweis)
                    }
                }
            }
            .font(.subheadline)
        }
        if let vergleich = pruefung.vergleichHtml { InhaltAnsicht(html: vergleich) }
    }
}

private extension UebenAufgedeckt {
    /// Stichpunkt-Abgleich des Servers (ohne KI): welche Punkte der Musterlösung in der eigenen Antwort stehen.
    /// Maschinelle Hilfe trägt Indigo und die Linie links, wie alles von Sensei.
    struct Stichpunkte: View {
        let abgleich: UebenLoesung.Abgleich

        var body: some View {
            VStack(alignment: .leading, spacing: 8) {
                Text(abgleich.titel).font(.etikett).textCase(.uppercase).tracking(1.3).foregroundStyle(Color.ai)
                ForEach(Array(abgleich.punkte.enumerated()), id: \.offset) { _, punkt in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(punkt.erkannt ? "✓" : "·").fontWeight(.semibold).foregroundStyle(punkt.erkannt ? Color.matcha : Color.sumiMittel)
                            .frame(width: 16).accessibilityLabel(punkt.erkannt ? "erkannt" : "nicht erkannt")
                        Text(hervorgehoben(punkt)).foregroundStyle(punkt.erkannt ? Color.sumi : Color.sumiMittel)
                    }
                    .font(.subheadline)
                }
                (Text(abgleich.vorschlagText).fontWeight(.semibold) + Text(" · " + abgleich.hinweis).foregroundStyle(Color.sumiMittel)).font(.footnote)
            }
            .padding(.horizontal, SakuMass.rand).padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.washiHell)
            .overlay(alignment: .leading) { Color.ai.frame(width: 2) }
            .clipShape(UnevenRoundedRectangle(bottomTrailingRadius: SakuMass.radius, topTrailingRadius: SakuMass.radius))
        }

        /// Getroffene Wörter fett und unterlegt, wie <mark> im Browser.
        private func hervorgehoben(_ punkt: UebenLoesung.Abgleich.Punkt) -> AttributedString {
            punkt.teile.reduce(into: AttributedString()) { text, teil in
                var stueck = AttributedString(teil.text)
                if teil.treffer {
                    stueck.font = .subheadline.weight(.semibold)
                    stueck.backgroundColor = Color.ai.opacity(0.22)
                }
                text += stueck
            }
        }
    }
}
