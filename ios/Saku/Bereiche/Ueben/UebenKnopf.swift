import SwiftUI

/// Zeile mit einem Sprung in einen anderen Bereich oder eine andere Runde (`wegweiser.oeffne`).
struct UebenVerweisKnopf: View {
    let verweis: UebenVerweis
    @Environment(Wegweiser.self) private var wegweiser

    var body: some View {
        Button { wegweiser.oeffne(verweis.pfad) } label: {
            Text(verweis.titel).multilineTextAlignment(.leading).frame(minHeight: 44, alignment: .leading).contentShape(Rectangle())
        }
    }
}
