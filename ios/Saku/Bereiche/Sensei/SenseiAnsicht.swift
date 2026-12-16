import SwiftUI

/// Einstieg in den Bereich Sensei (Reiter in Bereiche.swift): „Frag Sensei“, der freie Chat über alle Prüfungen mit Quellen.
/// Das Gespräch liegt beim Server; die App merkt sich nur seine Kennung. So ist es wieder da, wenn die Ansicht verworfen
/// war (iPhone: zurück zu „Mehr“), ohne dass eine Frage noch einmal gestellt wird.
struct SenseiAnsicht: View {
    @Environment(Sitzung.self) private var sitzung
    @Environment(Wegweiser.self) private var wegweiser
    @AppStorage("sensei.gespraech") private var gespraech = ""
    /// Zählt neue Gespräche: jedes lädt frisch und beginnt mit leeren Ansichten.
    @State private var anlauf = 0

    var body: some View {
        NavigationStack {
            Laden(kennung: anlauf) {
                let stand: SenseiStand = try await sitzung.hole("sensei", ["gespraech": gespraech.isEmpty ? nil : gespraech])
                gespraech = stand.gespraech
                return stand
            } inhalt: { stand in
                SenseiGespraech(sitzung: sitzung, stand: stand)
            }
            .navigationTitle("Sensei")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if sitzung.senseiBereit {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Neues Gespräch", systemImage: "square.and.pencil") {
                            gespraech = ""
                            anlauf += 1
                        }
                    }
                }
            }
        }
        // Sensei hat keine Unterseiten: Ein Ziel ist mit dem Öffnen des Reiters erreicht
        .onChange(of: wegweiser.ziel, initial: true) { _ = wegweiser.abholen(.sensei) }
    }
}

/// Fragen und Antworten eines Gesprächs. Was beim Laden schon da war, kommt vom Server; neue Antworten strömen.
@MainActor @Observable
private final class SenseiChat {
    enum Beitrag {
        case du(String)
        case sensei(SenseiAntwort)
    }

    private let sitzung: Sitzung
    private(set) var stand: SenseiStand
    private(set) var beitraege: [Beitrag]
    var frage = ""

    init(sitzung: Sitzung, stand: SenseiStand) {
        self.sitzung = sitzung
        self.stand = stand
        beitraege = stand.nachrichten.map { $0.vonSensei ? .sensei(SenseiAntwort($0)) : .du($0.text) }
    }

    private var laeuft: Bool {
        if case .sensei(let antwort)? = beitraege.last { antwort.laeuft } else { false }
    }

    var kannFragen: Bool { stand.bereit && !laeuft && !frage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    /// Frisch vom Server (Reiter wieder geöffnet, zum Neuladen gezogen): ob Sensei bereit ist. Die Beiträge bleiben, wie
    /// sie hier stehen, samt laufender Antwort und Fehlersätzen.
    func auffrischen(_ neu: SenseiStand) {
        stand = neu
    }

    func fragen() {
        guard kannFragen else { return }
        let text = frage.trimmingCharacters(in: .whitespacesAndNewlines)
        frage = ""
        let antwort = SenseiAntwort()
        beitraege += [.du(text), .sensei(antwort)]
        antwort.fragen(sitzung, modus: "chat", SenseiFrage(frage: text, gespraech: stand.gespraech))
    }
}

private struct SenseiGespraech: View {
    let stand: SenseiStand
    @State private var chat: SenseiChat
    @FocusState private var schreibt: Bool

    init(sitzung: Sitzung, stand: SenseiStand) {
        self.stand = stand
        _chat = State(initialValue: SenseiChat(sitzung: sitzung, stand: stand))
    }

    var body: some View {
        ScrollViewReader { rolle in
            gespraech
                // eine neue Frage steht unten, auch wenn gerade weiter oben gelesen wurde
                .onChange(of: chat.beitraege.count) { rolle.scrollTo(Self.ende, anchor: .bottom) }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { fuss }
        .onChange(of: stand) { chat.auffrischen(stand) }
    }

    private static let ende = "ende"

    private var gespraech: some View {
        SakuSeite(titel: "Sensei") {
            SakuKopf(bild: "sensei", kanji: "先生", wort: "Sensei", titel: "Frag Sensei")
            if chat.beitraege.isEmpty, chat.stand.bereit {
                // U+2060: das schließende Anführungszeichen bleibt am Satz, iOS bräche sonst davor um
                Text(chat.stand.einleitung.replacingOccurrences(of: "“", with: "\u{2060}“")).font(.subheadline).foregroundStyle(Color.sumiMittel)
            }
            ForEach(Array(chat.beitraege.enumerated()), id: \.offset) { _, beitrag in
                Group {
                    switch beitrag {
                    case .du(let text):
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Du").etikett()
                            Text(text).foregroundStyle(Color.sumi).textSelection(.enabled)
                        }
                    case .sensei(let antwort):
                        SenseiAntwortAnsicht(antwort: antwort, mitTitel: false)
                    }
                }
                .padding(.top, 8)
            }
            Color.clear.frame(height: 1).id(Self.ende)
        }
        // das Ende bleibt im Blick, während die Antwort wächst; ein kurzes Gespräch beginnt trotzdem oben
        .defaultScrollAnchor(.bottom, for: .initialOffset)
        .defaultScrollAnchor(.bottom, for: .sizeChanges)
        .defaultScrollAnchor(.top, for: .alignment)
        .scrollDismissesKeyboard(.interactively)
    }

    /// Das Eingabefeld; ist Sensei aus oder pausiert, steht dort ruhig der Satz des Servers, warum.
    private var fuss: some View {
        VStack(spacing: 0) {
            Color.linie.frame(height: 1)
            Group {
                if chat.stand.bereit {
                    HStack(alignment: .bottom, spacing: 8) {
                        TextField(chat.stand.platzhalter, text: $chat.frage, axis: .vertical)
                            .lineLimit(1...5)
                            .focused($schreibt)
                            .padding(.vertical, 10)
                            .eingabefeld(fokus: schreibt)
                            .accessibilityLabel("Deine Frage")
                        Button("Fragen") {
                            schreibt = false  // Tastatur weg, sonst verdeckt sie die Antwort
                            chat.fragen()
                        }
                        .buttonStyle(SakuKnopf(gefuellt: true))
                        .disabled(!chat.kannFragen)
                    }
                } else if let hinweis = chat.stand.hinweis {
                    VStack(alignment: .leading, spacing: 8) {
                        SenseiEtikett()
                        SakuHinweis(hinweis, art: .sensei)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.horizontal, SakuMass.rand).padding(.vertical, 12)
            .frame(maxWidth: SakuMass.lesebreite)
            .frame(maxWidth: .infinity)
        }
        .background(Color.washi)
    }
}
