import SwiftUI

/// Die Saku-Farben aus docs/DESIGN.md, hell (Washi) und dunkel (Sumi). Papier und Tusche tragen die Oberfläche;
/// Zinnoberrot ist der eine Akzent (Fokus, aktuelle Station, Stempel, Logo) und nie die Farbe von Bedienelementen.
extension Color {
    static let washi = Color(hell: 0xF6F4EF, dunkel: 0x141412)       // Hintergrund
    static let washiHell = Color(hell: 0xFBFAF7, dunkel: 0x1C1B18)   // Karten, Flächen
    static let flaeche = Color(hell: 0xEDE9E1, dunkel: 0x24221F)     // gewählt, Code, ruhige Füllung
    static let sumi = Color(hell: 0x1F1D1A, dunkel: 0xECE8DF)        // Text, Bedienelemente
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
