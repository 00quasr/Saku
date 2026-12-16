import SwiftUI

/// Eine Station im Pfad: Stein mit Nummer an der Linie, Titel, darunter Stand und Fortschritt in den Worten des Servers.
/// Geschafft ist der Stein mit Tusche gefüllt, die aktuelle Station zinnoberrot, gesperrte sind gestrichelt und gedämpft;
/// der Stand steht immer auch als Wort da.
struct LernpfadTrittstein: View {
    let station: LernpfadStation
    /// Platz im Pfad ab 0: wählt die Form des Steins.
    let nr: Int
    let davor: LernpfadStation?
    let letzte: Bool

    private static let spur: CGFloat = 40

    var body: some View {
        HStack(spacing: 12) {
            stein.frame(width: Self.spur)
            VStack(alignment: .leading, spacing: 2) {
                Text(station.titel).font(.ueberschrift).foregroundStyle(station.gesperrt ? Color.sumiMittel : Color.sumi)
                    .multilineTextAlignment(.leading)
                stand
                Text(station.fortschritt).monospacedDigit()
            }
            .font(.footnote)
            .foregroundStyle(Color.sumiMittel)
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Color.sumiMittel).accessibilityHidden(true)
        }
        .padding(.vertical, 16)
        .frame(minHeight: SakuMass.tippflaeche)
        // im Hintergrund, damit die Linie so hoch wird wie die Zeile; der Stein liegt darüber
        .background(alignment: .leading) { linie }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Station \(station.position): \(station.titel)")
        .accessibilityValue("\(station.gesperrt || station.stand == "leer" ? "" : "\(station.stufeWort), ")\(station.standText), \(station.fortschritt)")
        .accessibilityAddTraits(station.aktuell ? .isSelected : [])
    }

    /// Wachstumsstufe (wie im Web nur, wo die Station schon offen ist) und Stand als ein Satz: bei großer Schrift bricht er um.
    private var stand: Text {
        let wort = Text(station.standText).fontWeight(station.aktuell ? .semibold : .regular)
            .foregroundStyle(station.aktuell ? Color.shu : Color.sumiMittel)
        if station.gesperrt { return Text("\(Image(systemName: "lock")) \(wort)") }
        if station.stand == "leer" { return wort }
        return Text("\(Text(station.stufeZeichen).font(.mincho(13, relativeTo: .footnote)).foregroundStyle(Color.sumi)) \(station.stufeWort) · \(wort)")
    }

    /// Der Stein trägt die Nummer der Station. Die aktuelle ist größer und zinnoberrot; jeder Stein liegt ein wenig anders.
    private var stein: some View {
        let form = LernpfadStein.formen[nr % LernpfadStein.formen.count]
        let rand: Color = station.aktuell ? .shu : station.gesperrt ? .sumiMittel : .sumi
        let kante: CGFloat = station.aktuell ? 36 : 30
        return form.fill(station.gesperrt ? Color.washi : rand)
            .overlay(form.stroke(rand, style: StrokeStyle(lineWidth: 1.5, dash: station.gesperrt ? [3, 3] : [])))
            .frame(width: kante + CGFloat(nr % 3) * 2 - 2, height: kante)
            .rotationEffect(.degrees(Double(nr % 3) * 10 - 10))
            .overlay {
                Text("\(station.position)").font(.footnote.weight(.semibold)).monospacedDigit()
                    .foregroundStyle(station.gesperrt ? Color.sumiMittel : Color.washi)
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)  // die Nummer bleibt im Stein, Titel und Stand daneben wachsen
            }
            .accessibilityHidden(true)
    }

    /// Bis zur aktuellen Station durchgezogen, danach gepunktet.
    private var linie: some View {
        VStack(spacing: 0) {
            LernpfadLinie(gepunktet: davor.map { $0.aktuell || $0.gesperrt } ?? false).opacity(davor == nil ? 0 : 1)
            LernpfadLinie(gepunktet: station.aktuell || station.gesperrt).opacity(letzte ? 0 : 1)
        }
        .frame(width: Self.spur)
        .accessibilityHidden(true)
    }
}

/// Trittstein: kein perfekter Kreis, sondern vier leicht verschiedene Ecken, wie `.stein` in der Web-Oberfläche (docs/DESIGN.md).
struct LernpfadStein: Shape {
    /// Eckradien als Anteil der Breite und der Höhe, ab oben links im Uhrzeigersinn (wie border-radius in CSS).
    let breit: [CGFloat]
    let hoch: [CGFloat]

    static let formen = [
        LernpfadStein(breit: [0.48, 0.52, 0.45, 0.55], hoch: [0.55, 0.45, 0.52, 0.48]),
        LernpfadStein(breit: [0.55, 0.45, 0.50, 0.50], hoch: [0.45, 0.55, 0.48, 0.52]),
        LernpfadStein(breit: [0.45, 0.55, 0.55, 0.45], hoch: [0.50, 0.50, 0.45, 0.55]),
    ]

    func path(in r: CGRect) -> Path {
        // wie CSS: passen die Radien einer Seite zusammen nicht hinein, schrumpfen alle im selben Maß
        let enge = max(1, breit[0] + breit[1], breit[2] + breit[3], hoch[1] + hoch[2], hoch[3] + hoch[0])
        let x = breit.map { $0 / enge * r.width }, y = hoch.map { $0 / enge * r.height }
        let k: CGFloat = 0.5523  // Viertelellipse als Bézierkurve
        var pfad = Path()
        pfad.move(to: CGPoint(x: r.minX + x[0], y: r.minY))
        pfad.addLine(to: CGPoint(x: r.maxX - x[1], y: r.minY))
        pfad.addCurve(to: CGPoint(x: r.maxX, y: r.minY + y[1]),
                      control1: CGPoint(x: r.maxX - x[1] * (1 - k), y: r.minY), control2: CGPoint(x: r.maxX, y: r.minY + y[1] * (1 - k)))
        pfad.addLine(to: CGPoint(x: r.maxX, y: r.maxY - y[2]))
        pfad.addCurve(to: CGPoint(x: r.maxX - x[2], y: r.maxY),
                      control1: CGPoint(x: r.maxX, y: r.maxY - y[2] * (1 - k)), control2: CGPoint(x: r.maxX - x[2] * (1 - k), y: r.maxY))
        pfad.addLine(to: CGPoint(x: r.minX + x[3], y: r.maxY))
        pfad.addCurve(to: CGPoint(x: r.minX, y: r.maxY - y[3]),
                      control1: CGPoint(x: r.minX + x[3] * (1 - k), y: r.maxY), control2: CGPoint(x: r.minX, y: r.maxY - y[3] * (1 - k)))
        pfad.addLine(to: CGPoint(x: r.minX, y: r.minY + y[0]))
        pfad.addCurve(to: CGPoint(x: r.minX + x[0], y: r.minY),
                      control1: CGPoint(x: r.minX, y: r.minY + y[0] * (1 - k)), control2: CGPoint(x: r.minX + x[0] * (1 - k), y: r.minY))
        pfad.closeSubpath()
        return pfad
    }
}

/// Stück der senkrechten Linie zwischen zwei Steinen.
private struct LernpfadLinie: View {
    let gepunktet: Bool

    var body: some View {
        Senkrechte().stroke(Color.sumiMittel, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: gepunktet ? [1, 5] : []))
    }

    private struct Senkrechte: Shape {
        func path(in r: CGRect) -> Path {
            Path { pfad in
                pfad.move(to: CGPoint(x: r.midX, y: r.minY))
                pfad.addLine(to: CGPoint(x: r.midX, y: r.maxY))
            }
        }
    }
}
