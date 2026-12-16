import SwiftUI

/// Fahrschul-Status einer Teilaufgabe oder eines Themas: 8-pt-Punkt in Ampelfarbe plus Zeichen, nie nur Farbe.
/// `status` wie vom Server: "neu", "rot", "gelb", "gruen".
struct Statuspunkt: View {
    let status: String
    var mitWort = false

    private var zeichen: String { ["rot": "✕", "gelb": "◐", "gruen": "✓"][status] ?? "○" }
    private var wort: String { ["rot": "wackelig", "gelb": "im Aufbau", "gruen": "sicher"][status] ?? "neu" }

    /// Farbe eines Status für Punkte, Balken und Zeichen (Füllung; als Schrift bei „gelb“ `Color.yamabukiText`).
    static func farbe(_ status: String) -> Color {
        ["rot": Color.beni, "gelb": .yamabuki, "gruen": .matcha][status] ?? .sumiMittel
    }

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(Self.farbe(status).opacity(status == "neu" ? 0.5 : 1)).frame(width: 8, height: 8)
            // gleich breit: in Listen und Legenden steht der Text bündig
            Text(zeichen).frame(minWidth: 14).foregroundStyle(status == "neu" ? Color.sumiMittel : Color.sumi)
            if mitWort { Text(wort).foregroundStyle(status == "neu" ? Color.sumiMittel : Color.sumi) }
        }
        .font(.footnote)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(wort)
    }
}
