import SwiftUI

/// Leiste am unteren Rand einer Seite, über Reiterleiste und Tastatur: das Naheliegende (Prüfen, Weiter, Blättern) bleibt
/// erreichbar, ohne zu scrollen. `.safeAreaInset(edge: .bottom, spacing: 0) { SakuLeiste { … } }`
/// Wie die Leisten von iOS wächst sie nur bis zur ersten Stufe der Bedienungshilfen: sonst verdeckte sie den Inhalt.
struct SakuLeiste<Inhalt: View>: View {
    @ViewBuilder let inhalt: Inhalt

    var body: some View {
        VStack(alignment: .leading, spacing: 8) { inhalt }
            .padding(.horizontal, SakuMass.rand).padding(.vertical, 8)
            .frame(maxWidth: SakuMass.lesebreite)
            .frame(maxWidth: .infinity)
            .background(Color.washi)
            .overlay(alignment: .top) { Color.linie.frame(height: 1) }
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }
}

/// Blättern durch die Seiten eines Hefts (Simulation, Auswertung, Sprint, Probeprüfung): zurück, zur Übersicht aller
/// Seiten, weiter. Vor der ersten und nach der letzten Seite liegt die Übersicht; das entscheidet der Aufrufer.
/// Solange die Tastatur offen ist, schließt der mittlere Knopf sie: Freitext und Ziffernblock haben kein „Fertig“.
struct SakuBlaettern: View {
    /// „Aufgabe 2 von 5“
    let titel: String
    let zurueck: () -> Void
    let weiter: () -> Void
    let uebersicht: () -> Void
    @State private var tippt = false

    var body: some View {
        SakuLeiste {
            HStack(spacing: 8) {
                Button(action: zurueck) { Image(systemName: "chevron.left").frame(minWidth: 24) }
                    .buttonStyle(SakuKnopf()).accessibilityLabel("Zurück")
                if tippt {
                    Button { sakuTastaturSchliessen() } label: {
                        Label("Fertig", systemImage: "keyboard.chevron.compact.down").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(SakuKnopf()).accessibilityHint("Schließt die Tastatur.")
                } else {
                    Button(action: uebersicht) {
                        Label(titel, systemImage: "list.bullet").monospacedDigit().lineLimit(1).minimumScaleFactor(0.8).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(SakuKnopf()).accessibilityHint("Zeigt die Übersicht.")
                }
                Button(action: weiter) { Image(systemName: "chevron.right").frame(minWidth: 24) }
                    .buttonStyle(SakuKnopf(gefuellt: true)).accessibilityLabel("Weiter")
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in tippt = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in tippt = false }
    }
}

/// Knopf einer Leiste, der die Tastatur schließt; nur zu sehen, solange sie offen ist. Für Seiten mit Freitext, dessen
/// Eingabetaste eine neue Zeile ist.
struct SakuTastaturFertig: View {
    @State private var tippt = false

    var body: some View {
        Group {
            if tippt {
                Button { sakuTastaturSchliessen() } label: { Image(systemName: "keyboard.chevron.compact.down").frame(minWidth: 24) }
                    .buttonStyle(SakuKnopf()).accessibilityLabel("Tastatur schließen")
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in tippt = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in tippt = false }
    }
}

/// Tastatur schließen, gleich welches Feld sie geöffnet hat (auch UITextView, das den Fokus von SwiftUI nicht kennt).
@MainActor func sakuTastaturSchliessen() {
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
}

extension View {
    /// Auf einer Seite eines Hefts führt „Zurück“ zur Übersicht des Hefts, nicht aus ihm heraus: die Seiten sind ein Zustand
    /// der Ansicht, keine Ebenen der Navigation. Die Wischgeste vom Rand ist auf diesen Seiten aus.
    func zurueckZurUebersicht(_ aktion: @escaping () -> Void) -> some View {
        navigationBarBackButtonHidden()
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(action: aktion) { Image(systemName: "chevron.backward").fontWeight(.semibold) }.accessibilityLabel("Zur Übersicht")
                }
            }
    }
}
