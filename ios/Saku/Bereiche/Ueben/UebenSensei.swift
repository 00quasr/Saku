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
            let gesperrt = antwort.laeuft || uebung.laeuft
            VStack(alignment: .leading, spacing: 8) {
                SenseiEtikett()
                // eine leise Reihe, die neben „Lösung zeigen“ zurücktritt; bei großer Schrift zwei mal zwei, zuletzt untereinander
                ViewThatFits(in: .horizontal) {
                    reihe(Self.modi[...])
                    VStack(spacing: 0) {
                        reihe(Self.modi[..<2])
                        Color.linie.frame(height: 1)
                        reihe(Self.modi[2...])
                    }
                    VStack(spacing: 0) {
                        ForEach(Self.modi.indices, id: \.self) { stelle in
                            if stelle > 0 { Color.linie.frame(height: 1) }
                            reihe(Self.modi[stelle...stelle])
                        }
                    }
                }
                .flaeche()
                .disabled(gesperrt)
                .opacity(gesperrt ? 0.5 : 1)
                if antwort.begonnen {
                    SenseiAntwortAnsicht(antwort: antwort) { bewertung in
                        Task { await uebung.uebernehmen(bewertung) }
                    }
                    .disabled(uebung.laeuft)
                    .padding(.top, 8)
                    .transition(.tusche)
                }
            }
        }
    }

    private func reihe(_ modi: ArraySlice<(String, String)>) -> some View {
        HStack(spacing: 0) {
            ForEach(Array(modi.enumerated()), id: \.element.0) { stelle, modus in
                if stelle > 0 { Color.linie.frame(width: 1) }
                Button {
                    // Tastatur weg, sonst verdeckt sie die Antwort
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    // „Prüfen“ vergleicht die eigene Antwort mit dem Lösungshinweis; fehlt sie, sagt der Server, was zu tun ist
                    antwort.fragen(sitzung, modus: modus.0, SenseiFrage(teilaufgabe: teilaufgabe, antwort: modus.0 == "pruefen" ? uebung.wert.text : nil))
                } label: {
                    Text(modus.1).font(.subheadline.weight(.medium)).foregroundStyle(Color.ai)
                        .padding(.horizontal, 8)
                        .frame(maxWidth: .infinity, minHeight: SakuMass.tippflaeche)
                }
                .buttonStyle(.zeile)
                .accessibilityLabel("Sensei: \(modus.1)")
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}
