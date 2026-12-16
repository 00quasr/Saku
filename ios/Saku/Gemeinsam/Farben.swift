import SwiftUI

/// Die Saku-Farben aus docs/DESIGN.md, hell (Washi) und dunkel (Sumi).
extension Color {
    static let washi = Color(hell: 0xF6F4EF, dunkel: 0x141412)       // Hintergrund
    static let washiHell = Color(hell: 0xFBFAF7, dunkel: 0x1C1B18)   // Karten, Flächen
    static let sumi = Color(hell: 0x1F1D1A, dunkel: 0xECE8DF)        // Text
    static let sumiMittel = Color(hell: 0x6B665D, dunkel: 0xA39E92)  // Sekundärtext
    static let linie = Color(hell: 0xE4DFD5, dunkel: 0x2E2B27)       // Linien, Status „neu“
    static let shu = Color(hell: 0xB8422B, dunkel: 0xE06241)         // die Akzentfarbe, nie ein Status
    static let ai = Color(hell: 0x2F4A63, dunkel: 0x8FA9C4)          // alles von Sensei
    static let beni = Color(hell: 0xA63A3A, dunkel: 0xD46A5E)        // wackelig, Fehler
    static let yamabuki = Color(hell: 0xA97A22, dunkel: 0xD9AE4F)    // im Aufbau
    static let yamabukiText = Color(hell: 0x88621B, dunkel: 0xD9AE4F) // dasselbe Gelb als Schrift (4,5 : 1)
    static let matcha = Color(hell: 0x547147, dunkel: 0x8DAA7A)      // sicher

    init(hell: UInt32, dunkel: UInt32) {
        self.init(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dunkel) : UIColor(hex: hell) })
    }
}

private extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

/// Schriften: Titel und Kanji mit Serifen, Zahlen tabellarisch, Code in Festbreite.
// shortcut: Systemschriften statt Inter, Shippori Mincho und JetBrains Mono; bei Bedarf die Schriften als TTF ins Bündel legen.
extension Font {
    static let titel = Font.system(.title, design: .serif).weight(.semibold)
    static let ueberschrift = Font.system(.title3, design: .serif).weight(.semibold)
    static let zahlGross = Font.system(size: 56, weight: .light).monospacedDigit()
    static let etikett = Font.caption2.weight(.medium)
    static let code = Font.system(.callout, design: .monospaced)
}

extension View {
    /// Etikett über Titeln: Versalien, gesperrt, gedämpft (Bereichsnamen, Abschnitte).
    func etikett() -> some View {
        font(.etikett).textCase(.uppercase).tracking(1.3).foregroundStyle(Color.sumiMittel)
    }

    /// Fläche einer Karte: 1 px Linie, 6 px Radius, kein Schatten.
    func karte() -> some View {
        padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.washiHell, in: RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.linie, lineWidth: 1))
    }
}
