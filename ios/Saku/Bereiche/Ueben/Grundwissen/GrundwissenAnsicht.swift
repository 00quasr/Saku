import SwiftUI

/// Grundwissen: Begriffs-Karten. Begriff lesen, Definition aufdecken, sich bewerten; umgekehrt die Definition lesen und
/// unter vier Begriffen wählen. Welche Karte kommt, was zur Wahl steht und was richtig ist, entscheidet der Server.
struct GrundwissenAnsicht: View {
    @Environment(Sitzung.self) private var sitzung
    @State private var umgekehrt: Bool

    init(umgekehrt: Bool) {
        _umgekehrt = State(initialValue: umgekehrt)
    }

    /// `id` unterscheidet jedes Laden: Reiter wieder geöffnet, zum Neuladen gezogen.
    private struct Geladen {
        let id = UUID()
        let stand: Grundwissen
    }

    var body: some View {
        // die Richtung wechselt die Runde selbst: Kopf und Schalter bleiben dabei stehen
        Laden {
            Geladen(stand: try await sitzung.hole("keiko/grundwissen", ["modus": umgekehrt ? "umgekehrt" : nil]))
        } inhalt: { geladen in
            GrundwissenRunde(geladen: geladen.stand, ladung: geladen.id, umgekehrt: $umgekehrt)
        }
        .navigationTitle("Grundwissen")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Karte für Karte bis zum Abschluss; jede Bewertung bringt die nächste Karte mit.
private struct GrundwissenRunde: View {
    private let geladen: Grundwissen
    private let ladung: UUID
    @Binding private var umgekehrt: Bool
    @Environment(Sitzung.self) private var sitzung
    @State private var stand: Grundwissen
    @State private var aufgedeckt = false
    @State private var laeuft = false
    @State private var fehler: String?

    init(geladen: Grundwissen, ladung: UUID, umgekehrt: Binding<Bool>) {
        self.geladen = geladen
        self.ladung = ladung
        _umgekehrt = umgekehrt
        _stand = State(initialValue: geladen)
    }

    var body: some View {
        SakuSeite(titel: "Grundwissen") {
            SakuKopf(bild: "keiko", kanji: "稽古", wort: "Üben", titel: "Grundwissen", schmal: true)
            Picker("Richtung", selection: $umgekehrt) {
                Text("Begriff → Definition").tag(false)
                Text("Definition → Begriff").tag(true)
            }
            .pickerStyle(.segmented)
            .disabled(laeuft)
            if let eben = stand.rueckmeldung {
                // Zeichen und Satz sagen es, die Farbe der Linie begleitet
                SakuHinweis("\(eben.richtig ? "✓" : "✗") \(eben.text)", art: eben.richtig ? .hinweis : .fehler)
                    .accessibilityLabel(eben.text)
            }
            if let karte = stand.karte {
                GrundwissenKarte(karte: karte, etikett: stand.etikett, umgekehrt: stand.umgekehrt, aufgedeckt: $aufgedeckt) { ergebnis, wahl in
                    hole { try await sitzung.sende("keiko/grundwissen/\(karte.id)/bewerten", GrundwissenSchritt(zustand: stand.zustand, ergebnis: ergebnis, wahl: wahl)) }
                }
                .disabled(laeuft)
                .id(karte.id)
            } else if let abschluss = stand.abschluss {
                GrundwissenAbschluss(abschluss: abschluss)
            }
            if let fehler { SakuHinweis(fehler, art: .fehler) }
        }
        .onChange(of: umgekehrt) {
            hole { try await sitzung.hole("keiko/grundwissen", ["modus": umgekehrt ? "umgekehrt" : nil]) }
        }
        // frisch vom Server: Eine offene Karte bleibt, ein Abschluss zeigt, was inzwischen fällig ist
        .onChange(of: ladung) { if stand.karte == nil { stand = geladen } }
    }

    /// Die nächste Karte: nach einer Bewertung oder in der anderen Richtung.
    private func hole(_ arbeit: @escaping () async throws -> Grundwissen) {
        guard !laeuft else { return }
        laeuft = true
        Task {
            defer { laeuft = false }
            do {
                stand = try await arbeit()
                aufgedeckt = false
                fehler = nil
            } catch {
                if !abgebrochen(error) { fehler = fehlertext(error) }
            }
        }
    }
}

/// Eine Begriffs-Karte: der Begriff mit der Definition zum Aufdecken, oder umgekehrt die Definition mit Begriffen zur Wahl.
private struct GrundwissenKarte: View {
    let karte: Grundwissen.Karte
    let etikett: String
    let umgekehrt: Bool
    @Binding var aufgedeckt: Bool
    /// Ergebnis (1, 2, 3) nach dem Aufdecken oder der gewählte Begriff.
    let bewerten: (_ ergebnis: Int?, _ wahl: Int?) -> Void

    var body: some View {
        // die Karteikarte: Begriff und Definition auf einem Blatt
        VStack(alignment: .leading, spacing: SakuMass.rand) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) {
                    Text(etikett).etikett().lineLimit(1)
                    Spacer(minLength: 12)
                    Statuspunkt(status: karte.status, mitWort: true)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(etikett).etikett()
                    Statuspunkt(status: karte.status, mitWort: true)
                }
            }
            if umgekehrt {
                if let html = karte.definitionHtml { InhaltAnsicht(html: html) }
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    Text(karte.name ?? "").font(.titel).accessibilityAddTraits(.isHeader)
                    if let haeufigkeit = karte.haeufigkeit { Text(haeufigkeit).kleinGedaempft() }
                }
                if aufgedeckt, let html = karte.definitionHtml {
                    Color.linie.frame(height: 1)
                    InhaltAnsicht(html: html).transition(.tusche)
                }
            }
        }
        .karte()
        if umgekehrt { auswahl } else { bewertung }
    }

    @ViewBuilder private var bewertung: some View {
        if aufgedeckt {
            VStack(alignment: .leading, spacing: 12) {
                Text("Wie lief’s?").font(.ueberschrift).accessibilityAddTraits(.isHeader)
                SakuBewertung { bewerten($0, nil) }
            }
            .padding(.top, 8)
            .transition(.tusche)
            if let fundstellen = karte.fundstellen { UebenVerweisKnopf(verweis: fundstellen).font(.footnote) }
        } else {
            Button { aufgedeckt = true } label: { Text("Definition aufdecken").frame(maxWidth: .infinity) }
                .buttonStyle(SakuKnopf(gefuellt: true))
                .frame(maxWidth: 420)
        }
    }

    @ViewBuilder private var auswahl: some View {
        if let hinweis = karte.hinweis {
            SakuHinweis(hinweis)
        } else {
            VStack(alignment: .leading, spacing: 12) {
                if let frage = karte.frage { Text(frage).font(.ueberschrift).accessibilityAddTraits(.isHeader) }
                VStack(spacing: 8) {
                    ForEach(karte.optionen) { option in
                        Button { bewerten(nil, option.id) } label: { Text(option.name).frame(maxWidth: .infinity) }
                            .buttonStyle(SakuKnopf())
                    }
                }
                .frame(maxWidth: 420)
            }
            .padding(.top, 8)
        }
    }
}

/// Keine Karte mehr: für heute geschafft, oder es gibt noch keine Begriffs-Karten.
private struct GrundwissenAbschluss: View {
    let abschluss: Grundwissen.Abschluss
    @Environment(Wegweiser.self) private var wegweiser

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(abschluss.titel).font(.titel).accessibilityAddTraits(.isHeader)
            if let text = abschluss.text { Text(text).foregroundStyle(Color.sumiMittel) }
        }
        .padding(.vertical, 8)
        VStack(spacing: 8) {
            ForEach(Array(abschluss.weiter.enumerated()), id: \.offset) { nr, verweis in
                Button { wegweiser.oeffne(verweis.pfad) } label: { Text(verweis.titel).frame(maxWidth: .infinity) }
                    .buttonStyle(SakuKnopf(gefuellt: nr == 0))
            }
        }
        .frame(maxWidth: 420)
    }
}
