import SwiftUI

/// Hanko-Stempel auf einem Ergebnis (docs/DESIGN.md): 合格 in Zinnoberrot bei bestanden, sonst 再 in Grau; senkrecht gesetzt,
/// leicht gedreht, mit Tuschekanten und einmal aufgedrückt. Daneben gehört immer der deutsche Satz.
/// `klein` ist die Marke in einer Zeile (Verlauf): ohne Aufdrücken.
struct SakuStempel: View {
    let bestanden: Bool
    var klein = false
    @ScaledMetric(relativeTo: .largeTitle) private var gross: CGFloat = 36
    @ScaledMetric(relativeTo: .footnote) private var schmal: CGFloat = 13
    @State private var gestempelt = false

    var body: some View {
        let mass = klein ? schmal : gross
        let farbe = bestanden ? Color.shu : Color.sumiMittel
        let da = klein || gestempelt
        VStack(spacing: mass * 0.1) {
            ForEach(Array(bestanden ? "合格" : "再"), id: \.self) { Text(String($0)) }
        }
        .font(.custom(SakuSchrift.mincho, fixedSize: mass))
        .foregroundStyle(farbe)
        .padding(.vertical, mass * 0.25).padding(.horizontal, mass * 0.2)
        .overlay(RoundedRectangle(cornerRadius: mass * 0.18).strokeBorder(farbe, lineWidth: klein ? 1.5 : 3))
        // Tuschekanten: wo der Stempel nicht ganz aufliegt, bleibt Papier
        .overlay { if !klein { Luecken().blendMode(.destinationOut) } }
        .compositingGroup()
        .rotationEffect(.degrees(da ? -6 : -14))
        .scaleEffect(da ? 1 : 1.6)
        .opacity(da ? 1 : 0)
        .padding(klein ? 2 : 6)  // Platz für die Drehung
        .onAppear { bewegt(.sakuStempel) { gestempelt = true } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(bestanden ? "Bestanden" : "Noch einmal")
        .accessibilityAddTraits(.isImage)
    }

    /// Kleine Fehlstellen, immer dieselben: ein Stempelabdruck, kein Flimmern.
    private struct Luecken: View {
        var body: some View {
            Canvas { bild, groesse in
                var saat: UInt64 = 7
                func zufall() -> CGFloat {
                    saat = saat &* 6364136223846793005 &+ 1442695040888963407
                    return CGFloat(saat >> 33) / CGFloat(UInt32.max >> 1)
                }
                for _ in 0..<70 {
                    let kante = 0.6 + zufall() * 1.6
                    let fleck = CGRect(x: zufall() * groesse.width, y: zufall() * groesse.height, width: kante * (1 + zufall()), height: kante)
                    bild.fill(Path(ellipseIn: fleck), with: .color(.black.opacity(0.5 + zufall() * 0.5)))
                }
            }
            .accessibilityHidden(true)
        }
    }
}
