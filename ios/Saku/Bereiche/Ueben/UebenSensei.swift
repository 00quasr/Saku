import SwiftUI

/// Sensei an der Karte, wie sensei/_keiko.html im Web: Tipp, Erklären, Prüfen und Variante, die Antwort strömt darunter.
/// Nur da, wenn Sensei bereit ist. Er antwortet nur auf einen Tipp auf einen der Knöpfe, nie von selbst; mit der nächsten
/// Karte beginnt die Ansicht leer.
struct UebenSenseiAnsicht: View {
    let uebung: Uebung
    let teilaufgabe: Int
    @Environment(Sitzung.self) private var sitzung
    @State private var antwort = SenseiAntwort()

    private static let modi = [("tipp", "Tipp"), ("erklaeren", "Erklären"), ("pruefen", "Prüfen"), ("variante", "Variante")]

    var body: some View {
        if sitzung.senseiBereit {
            VStack(alignment: .leading, spacing: 12) {
                SenseiEtikett()
                // nebeneinander, wenn sie passen (iPad, kleine Schrift), sonst zwei mal zwei
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) { knoepfe(breit: false) }
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible())], spacing: 8) { knoepfe(breit: true) }
                }
                .disabled(antwort.laeuft || uebung.laeuft)
                if antwort.begonnen {
                    SenseiAntwortAnsicht(antwort: antwort) { bewertung in
                        Task { await uebung.uebernehmen(bewertung) }
                    }
                    .disabled(uebung.laeuft)
                }
            }
        }
    }

    private func knoepfe(breit: Bool) -> some View {
        ForEach(Self.modi, id: \.0) { modus, wort in
            Button {
                // Tastatur weg, sonst verdeckt sie die Antwort
                UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                // „Prüfen“ vergleicht die eigene Antwort mit dem Lösungshinweis; fehlt sie, sagt der Server, was zu tun ist
                antwort.fragen(sitzung, modus: modus, SenseiFrage(teilaufgabe: teilaufgabe, antwort: modus == "pruefen" ? uebung.wert.text : nil))
            } label: {
                Text(wort).frame(maxWidth: breit ? .infinity : nil)
            }
            .buttonStyle(SakuKnopf())
            .accessibilityLabel("Sensei: \(wort)")
        }
    }
}
