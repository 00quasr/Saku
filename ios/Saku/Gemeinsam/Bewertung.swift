import SwiftUI

/// Selbstbewertung nach dem Aufdecken (Üben, Grundwissen): Nicht gewusst, Teilweise, Gewusst als drei gleich hohe Knöpfe,
/// jeder mit dem Zeichen aus dem Verlauf (✗ ~ ✓) in seiner Ampelfarbe; der vorgeschlagene ist gefüllt.
/// `SakuBewertung(vorschlag: 2) { ergebnis in … }` mit ergebnis 1, 2 oder 3.
struct SakuBewertung: View {
    /// Der Knopf (1, 2, 3), den Prüfung oder Abgleich nahelegen.
    var vorschlag: Int?
    let bewerten: (Int) -> Void
    @Environment(\.dynamicTypeSize) private var schriftgroesse

    private static let stufen: [(ergebnis: Int, zeichen: String, wort: String, farbe: Color)] = [
        (1, "✗", "Nicht gewusst", .beni), (2, "~", "Teilweise", .yamabukiText), (3, "✓", "Gewusst", .matcha)]

    var body: some View {
        // sehr große Schrift: untereinander statt drei schmaler Spalten
        let gross = schriftgroesse.isAccessibilitySize
        let anordnung = gross ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
        anordnung {
            ForEach(Self.stufen, id: \.ergebnis) { stufe in
                let vorgeschlagen = stufe.ergebnis == vorschlag
                Button { bewerten(stufe.ergebnis) } label: {
                    let inhalt = gross ? AnyLayout(HStackLayout(spacing: 12)) : AnyLayout(VStackLayout(spacing: 2))
                    inhalt {
                        // auf dem gefüllten Knopf trägt das Zeichen dessen Schriftfarbe: die Ampelfarbe hätte dort keinen Kontrast
                        Text(stufe.zeichen).font(.headline).foregroundStyle(vorgeschlagen ? AnyShapeStyle(.foreground) : AnyShapeStyle(stufe.farbe))
                            .accessibilityHidden(true)
                        Text(stufe.wort).font(.subheadline)
                    }
                    // SakuKnopf bringt 16 pt Rand mit: in drei Spalten bräche „Nicht gewusst“ damit um
                    .padding(.horizontal, gross ? 0 : -8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .buttonStyle(SakuKnopf(gefuellt: vorgeschlagen))
                .accessibilityValue(vorgeschlagen ? "vorgeschlagen" : "")
            }
        }
        // alle so hoch wie der höchste, auch wenn ein Wort umbricht
        .fixedSize(horizontal: false, vertical: true)
    }
}
