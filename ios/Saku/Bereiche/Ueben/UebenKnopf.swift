import SwiftUI

/// Knopf wie in der Web-Oberfläche: gefüllt mit Tusche für das Naheliegende, sonst mit feiner Linie; mindestens 44 pt hoch.
struct UebenKnopf: ButtonStyle {
    var gefuellt = false

    func makeBody(configuration: Configuration) -> some View {
        Flaeche(gefuellt: gefuellt, konfiguration: configuration)
    }

    // eigene Ansicht: nur dort kommt an, ob der Knopf gesperrt ist
    private struct Flaeche: View {
        let gefuellt: Bool
        let konfiguration: Configuration
        @Environment(\.isEnabled) private var aktiv

        var body: some View {
            konfiguration.label
                .font(.body.weight(.medium))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 16).padding(.vertical, 10)
                .frame(minHeight: 44)
                .foregroundStyle(gefuellt ? Color.washi : Color.sumi)
                .background(gefuellt ? Color.sumi : Color.washiHell, in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(gefuellt ? Color.sumi : Color.linie, lineWidth: 1))
                .opacity(konfiguration.isPressed ? 0.7 : aktiv ? 1 : 0.5)
                .contentShape(Rectangle())
        }
    }
}

/// Zeile mit einem Sprung in einen anderen Bereich oder eine andere Runde (`wegweiser.oeffne`).
struct UebenVerweisKnopf: View {
    let verweis: UebenVerweis
    @Environment(Wegweiser.self) private var wegweiser

    var body: some View {
        Button { wegweiser.oeffne(verweis.pfad) } label: {
            Text(verweis.titel).multilineTextAlignment(.leading).frame(minHeight: 44, alignment: .leading).contentShape(Rectangle())
        }
    }
}
