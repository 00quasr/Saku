import SwiftUI

/// Ensō der Prüfungsreife (docs/DESIGN.md): ein Pinselstrich, der sich mit dem Wert schließt; bei 満開 ganz und in Zinnoberrot.
struct Enso: View {
    let prozent: Double
    let mankai: Bool
    @State private var gezeichnet = 0.0
    @Environment(\.accessibilityReduceMotion) private var ohneBewegung

    var body: some View {
        ZStack {
            Circle().stroke(Color.linie, lineWidth: 6).scaleEffect(0.8)  // derselbe Radius wie der Strich
            Pinselstrich(anteil: gezeichnet).fill(mankai ? Color.shu : Color.sumi)
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(verbatim: "\(Int(prozent.rounded()))").font(.system(.title, weight: .light)).monospacedDigit()
                Text(verbatim: "%").font(.footnote).foregroundStyle(Color.sumiMittel)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .task(id: prozent) {
            withAnimation(ohneBewegung ? nil : .sakuEnso) { gezeichnet = mankai ? 1 : min(max(prozent / 100, 0), 1) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Prüfungsreife \(Int(prozent.rounded())) Prozent")
    }
}

/// Der Strich als Fläche: setzt satt auf, läuft dünner aus und wackelt leicht, wie mit dem Pinsel gezogen.
private struct Pinselstrich: Shape {
    var anteil: Double
    var animatableData: Double {
        get { anteil }
        set { anteil = newValue }
    }

    func path(in rahmen: CGRect) -> Path {
        guard anteil > 0 else { return Path() }
        let radius = min(rahmen.width, rahmen.height) * 0.4  // wie r = 48 im Feld von 120 der Web-Oberfläche
        let schritte = max(2, Int(anteil * 180))
        func punkt(_ t: Double, aussen: Bool) -> CGPoint {
            let druck = 1.3 - 0.75 * t + 0.07 * sin(t * 23)
            let abstand = radius * (1 + 0.012 * sin(t * 9)) + (aussen ? 0.5 : -0.5) * radius * 0.15 * druck
            let winkel = (-80 + 360 * t) * Double.pi / 180  // beginnt kurz nach zwölf Uhr, im Uhrzeigersinn
            return CGPoint(x: rahmen.midX + abstand * cos(winkel), y: rahmen.midY + abstand * sin(winkel))
        }
        let stellen = (0...schritte).map { anteil * Double($0) / Double(schritte) }
        var pfad = Path()
        pfad.addLines(stellen.map { punkt($0, aussen: true) } + stellen.reversed().map { punkt($0, aussen: false) })
        pfad.closeSubpath()
        return pfad
    }
}
