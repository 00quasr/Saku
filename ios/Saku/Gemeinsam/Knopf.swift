import SwiftUI

/// Knopf wie in der Web-Oberfläche: gefüllt mit Tusche für das Naheliegende, sonst mit feiner Linie; mindestens 44 pt hoch.
/// `.buttonStyle(SakuKnopf(gefuellt: true))`. Zinnoberrot bleibt Akzent (Fokus, aktuelle Station), es füllt keine Knöpfe.
/// Im Bereichs-Kopf steht er auf dem Bild: gefüllt hell wie Papier, sonst gläsern.
struct SakuKnopf: ButtonStyle {
    var gefuellt = false

    func makeBody(configuration: Configuration) -> some View {
        Flaeche(gefuellt: gefuellt, konfiguration: configuration)
    }

    // eigene Ansicht: nur dort kommt an, ob der Knopf gesperrt ist
    private struct Flaeche: View {
        let gefuellt: Bool
        let konfiguration: Configuration
        @Environment(\.isEnabled) private var aktiv
        @Environment(\.aufBild) private var aufBild

        // gesperrt tritt auch der gefüllte Knopf zurück: Fläche statt Tusche
        private var voll: Bool { gefuellt && aktiv }
        private var grund: Color { voll ? .sumi : aufBild ? .white.opacity(0.1) : gefuellt ? .flaeche : .washiHell }
        private var rand: Color { voll ? .sumi : aufBild ? .white.opacity(0.25) : .linie }

        var body: some View {
            konfiguration.label
                .font(.body.weight(.medium))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 16).padding(.vertical, 10)
                .frame(minHeight: SakuMass.tippflaeche)
                .foregroundStyle(voll ? Color.washi : aktiv ? Color.sumi : Color.sumiMittel)
                .background(grund, in: RoundedRectangle(cornerRadius: SakuMass.radius))
                .overlay(RoundedRectangle(cornerRadius: SakuMass.radius).strokeBorder(rand, lineWidth: 1))
                .opacity(konfiguration.isPressed ? 0.7 : 1)
                .contentShape(Rectangle())
                .bewegung(.sakuKurz, value: konfiguration.isPressed)
        }
    }
}
