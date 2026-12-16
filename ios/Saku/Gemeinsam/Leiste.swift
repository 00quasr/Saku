import SwiftUI

/// Leiste am unteren Rand einer Seite, über Reiterleiste und Tastatur: das Naheliegende (Prüfen, Weiter, Blättern) bleibt
/// erreichbar, ohne zu scrollen. `.safeAreaInset(edge: .bottom, spacing: 0) { SakuLeiste { … } }`
struct SakuLeiste<Inhalt: View>: View {
    @ViewBuilder let inhalt: Inhalt

    var body: some View {
        VStack(alignment: .leading, spacing: 8) { inhalt }
            .padding(.horizontal, SakuMass.rand).padding(.vertical, 8)
            .frame(maxWidth: SakuMass.lesebreite)
            .frame(maxWidth: .infinity)
            .background(Color.washi)
            .overlay(alignment: .top) { Color.linie.frame(height: 1) }
    }
}

/// Blättern durch die Seiten eines Hefts (Simulation, Auswertung, Sprint, Probeprüfung): zurück, zur Übersicht aller
/// Seiten, weiter. Vor der ersten und nach der letzten Seite liegt die Übersicht; das entscheidet der Aufrufer.
struct SakuBlaettern: View {
    /// „Aufgabe 2 von 5“
    let titel: String
    let zurueck: () -> Void
    let weiter: () -> Void
    let uebersicht: () -> Void

    var body: some View {
        SakuLeiste {
            HStack(spacing: 8) {
                Button(action: zurueck) { Image(systemName: "chevron.left").frame(minWidth: 24) }
                    .buttonStyle(SakuKnopf()).accessibilityLabel("Zurück")
                Button(action: uebersicht) {
                    Label(titel, systemImage: "list.bullet").monospacedDigit().lineLimit(1).minimumScaleFactor(0.8).frame(maxWidth: .infinity)
                }
                .buttonStyle(SakuKnopf()).accessibilityHint("Zeigt die Übersicht.")
                Button(action: weiter) { Image(systemName: "chevron.right").frame(minWidth: 24) }
                    .buttonStyle(SakuKnopf(gefuellt: true)).accessibilityLabel("Weiter")
            }
        }
    }
}
