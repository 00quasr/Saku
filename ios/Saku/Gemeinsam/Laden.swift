import SwiftUI

/// Lädt beim Erscheinen und zeigt Fortschritt, den Fehler mit „Noch einmal“ oder den Inhalt; Ziehen lädt neu.
///
///     Laden { try await sitzung.hole("heute") as Heute } inhalt: { heute in … }
///
/// Ändert sich `kennung` (z. B. ein Filter), wird neu geladen.
struct Laden<Wert, Kennung: Equatable, Inhalt: View>: View {
    var kennung: Kennung
    let holen: () async throws -> Wert
    @ViewBuilder let inhalt: (Wert) -> Inhalt
    @State private var wert: Wert?
    @State private var fehler: String?

    var body: some View {
        Group {
            if let wert {
                inhalt(wert).transition(.opacity)
            } else if let fehler {
                SakuLeer("Das hat nicht geklappt.", text: fehler) {
                    Button("Noch einmal") { Task { await laden() } }.buttonStyle(SakuKnopf())
                }
            } else {
                ProgressView().tint(Color.sumiMittel).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(Color.washi.ignoresSafeArea())
        // der Inhalt blendet kurz ein, nur über die Deckkraft, wie beim Bereichswechsel der Web-Oberfläche
        .bewegung(.sakuKurz, value: wert != nil)
        .onChange(of: kennung) {
            wert = nil
            fehler = nil
        }
        .task(id: kennung) { await laden() }
        .refreshable { await laden() }
    }

    private func laden() async {
        do {
            wert = try await holen()
            fehler = nil
        } catch {
            if !abgebrochen(error) { fehler = fehlertext(error) }
        }
    }
}

extension Laden where Kennung == Int {
    init(_ holen: @escaping () async throws -> Wert, @ViewBuilder inhalt: @escaping (Wert) -> Inhalt) {
        self.init(kennung: 0, holen: holen, inhalt: inhalt)
    }
}

/// Verlässt man die Ansicht, bricht der Aufruf ab: kein Fehler für die Anzeige.
func abgebrochen(_ fehler: Error) -> Bool {
    fehler is CancellationError || (fehler as? URLError)?.code == .cancelled
}

/// Ein Satz für die Anzeige: der des Servers, sonst der des Systems.
func fehlertext(_ fehler: Error) -> String {
    if fehler is DecodingError { return "Die Antwort des Servers passt nicht zu dieser Version der App." }
    return fehler.localizedDescription
}

/// Bereich, den es in der App noch nicht gibt.
struct Platzhalter: View {
    let titel: String

    var body: some View {
        NavigationStack {
            SakuLeer(titel, text: "Dieser Bereich wird gerade gebaut.")
                .navigationTitle(titel)
                .navigationBarTitleDisplayMode(.inline)
        }
    }
}
