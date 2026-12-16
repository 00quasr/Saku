import SwiftUI

/// Schriften nach docs/DESIGN.md: Titel, Überschriften und alles Japanische in Shippori Mincho (Schriften/, auf die Zeichen
/// aus zeichen.txt reduziert), Fließtext in der Systemschrift, Zahlen tabellarisch. Alles wächst mit der Textgröße des Geräts.
extension Font {
    /// Shippori Mincho SemiBold: `groesse` Punkt bei normaler Textgröße, wächst wie `stil`.
    static func mincho(_ groesse: CGFloat, relativeTo stil: TextStyle = .body) -> Font {
        .custom(SakuSchrift.mincho, size: groesse, relativeTo: stil)
    }

    static let titel = mincho(28, relativeTo: .title)
    static let ueberschrift = mincho(20, relativeTo: .title3)
    /// Kanji und Kana neben einem deutschen Wort (Wachstumsstufe, Zeichen eines Bereichs).
    static let kanji = mincho(17, relativeTo: .body)
    static let zahlGross = Font.system(size: 56, weight: .light).monospacedDigit()
    /// Kennzahl in einer Karte: groß und leicht.
    static let zahl = Font.system(.largeTitle, weight: .light).monospacedDigit()
    static let etikett = Font.caption2.weight(.medium)
    static let code = Font.system(.callout, design: .monospaced)
}

extension Text {
    /// Metadaten: klein, gedämpft, Ziffern tabellarisch.
    func kleinGedaempft() -> some View {
        font(.footnote).monospacedDigit().foregroundStyle(Color.sumiMittel)
    }
}

enum SakuSchrift {
    static let mincho = "ShipporiMincho-SemiBold"

    /// Was nur UIKit einstellen kann, einmal beim Start der App: Titel der Navigationsleisten in Mincho und Tusche
    /// und der Segment-Schalter in den Farben des Papiers.
    @MainActor static func einrichten() {
        func mincho(_ groesse: CGFloat, _ stil: UIFont.TextStyle, hoechstens: CGFloat) -> UIFont {
            let schrift = UIFont(name: Self.mincho, size: groesse) ?? .systemFont(ofSize: groesse, weight: .semibold)
            return UIFontMetrics(forTextStyle: stil).scaledFont(for: schrift, maximumPointSize: hoechstens)
        }
        let tusche = UIColor(Color.sumi)
        let leiste = UINavigationBar.appearance()
        leiste.titleTextAttributes = [.font: mincho(18, .headline, hoechstens: 28), .foregroundColor: tusche]
        leiste.largeTitleTextAttributes = [.font: mincho(32, .largeTitle, hoechstens: 48), .foregroundColor: tusche]

        let schalter = UISegmentedControl.appearance()
        schalter.selectedSegmentTintColor = UIColor(Color.washiHell)
        schalter.backgroundColor = UIColor(Color.flaeche)
        schalter.setTitleTextAttributes([.foregroundColor: UIColor(Color.sumiMittel)], for: .normal)
        schalter.setTitleTextAttributes([.foregroundColor: tusche], for: .selected)
    }
}
