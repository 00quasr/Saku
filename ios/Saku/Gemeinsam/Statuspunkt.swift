import SwiftUI

/// Fahrschul-Status einer Teilaufgabe oder eines Themas: Punkt in Ampelfarbe plus Zeichen, nie nur Farbe.
/// `status` wie vom Server: "neu", "rot", "gelb", "gruen".
struct Statuspunkt: View {
    let status: String
    var mitWort = false

    private var zeichen: String { ["rot": "✕", "gelb": "◐", "gruen": "✓"][status] ?? "○" }
    private var wort: String { ["rot": "wackelig", "gelb": "im Aufbau", "gruen": "sicher"][status] ?? "neu" }
    private var farbe: Color { Self.farbe(status) }

    /// Farbe eines Status für Punkte, Balken und Zeichen (Füllung; als Schrift bei „gelb“ `Color.yamabukiText`).
    static func farbe(_ status: String) -> Color {
        ["rot": Color.beni, "gelb": .yamabuki, "gruen": .matcha][status] ?? .sumiMittel
    }

    var body: some View {
        HStack(spacing: 4) {
            Text(zeichen).foregroundStyle(farbe).accessibilityHidden(true)
            if mitWort { Text(wort) }
        }
        .font(.footnote)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(wort)
    }
}
