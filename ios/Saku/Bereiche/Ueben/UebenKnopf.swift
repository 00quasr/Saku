import SwiftUI

/// Verweis mit einem Sprung in einen anderen Bereich oder eine andere Runde (`wegweiser.oeffne`), unterstrichen wie im Text.
struct UebenVerweisKnopf: View {
    let verweis: UebenVerweis
    @Environment(Wegweiser.self) private var wegweiser

    var body: some View {
        Button(verweis.titel) { wegweiser.oeffne(verweis.pfad) }.buttonStyle(.verweis)
    }
}
