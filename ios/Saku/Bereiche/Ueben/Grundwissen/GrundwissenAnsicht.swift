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
        VStack(spacing: 0) {
            Picker("Richtung", selection: $umgekehrt) {
                Text("Begriff → Definition").tag(false)
                Text("Definition → Begriff").tag(true)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16).padding(.vertical, 8)
            .frame(maxWidth: 760)
            Laden(kennung: umgekehrt) { [umgekehrt] in
                Geladen(stand: try await sitzung.hole("keiko/grundwissen", ["modus": umgekehrt ? "umgekehrt" : nil]))
            } inhalt: { geladen in
                GrundwissenRunde(geladen: geladen.stand, ladung: geladen.id)
            }
        }
        .background(Color.washi)
        .navigationTitle("Grundwissen")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Karte für Karte bis zum Abschluss; jede Bewertung bringt die nächste Karte mit.
private struct GrundwissenRunde: View {
    private let geladen: Grundwissen
    private let ladung: UUID
    @Environment(Sitzung.self) private var sitzung
    @State private var stand: Grundwissen
    @State private var aufgedeckt = false
    @State private var laeuft = false
    @State private var fehler: String?

    init(geladen: Grundwissen, ladung: UUID) {
        self.geladen = geladen
        self.ladung = ladung
        _stand = State(initialValue: geladen)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if let eben = stand.rueckmeldung {
                    Label { Text(eben.text) } icon: {
                        Image(systemName: eben.richtig ? "checkmark.circle" : "xmark.circle").foregroundStyle(eben.richtig ? Color.matcha : Color.beni)
                    }
                    .font(.subheadline)
                    .karte()
                }
                if let karte = stand.karte {
                    GrundwissenKarte(karte: karte, etikett: stand.etikett, umgekehrt: stand.umgekehrt, aufgedeckt: $aufgedeckt) { ergebnis, wahl in
                        bewerten(karte, GrundwissenSchritt(zustand: stand.zustand, ergebnis: ergebnis, wahl: wahl))
                    }
                    .disabled(laeuft)
                    .id(karte.id)
                } else if let abschluss = stand.abschluss {
                    GrundwissenAbschluss(abschluss: abschluss)
                }
                if let fehler { Label(fehler, systemImage: "exclamationmark.triangle").font(.footnote).foregroundStyle(Color.beni) }
            }
            .padding(16)
            .frame(maxWidth: 760, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        // frisch vom Server: Eine offene Karte bleibt, ein Abschluss zeigt, was inzwischen fällig ist
        .onChange(of: ladung) { if stand.karte == nil { stand = geladen } }
    }

    private func bewerten(_ karte: Grundwissen.Karte, _ schritt: GrundwissenSchritt) {
        guard !laeuft else { return }
        laeuft = true
        Task {
            defer { laeuft = false }
            do {
                stand = try await sitzung.sende("keiko/grundwissen/\(karte.id)/bewerten", schritt)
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
    @Environment(\.dynamicTypeSize) private var schriftgroesse

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(alignment: .firstTextBaseline) {
                Text(etikett).etikett()
                Spacer()
                Statuspunkt(status: karte.status, mitWort: true)
            }
            if umgekehrt { auswahl } else { begriff }
        }
    }

    @ViewBuilder private var begriff: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(karte.name ?? "").font(.titel).accessibilityAddTraits(.isHeader)
            if let haeufigkeit = karte.haeufigkeit { Text(haeufigkeit).font(.footnote).foregroundStyle(Color.sumiMittel) }
        }
        if aufgedeckt {
            if let html = karte.definitionHtml { InhaltAnsicht(html: html) }
            Text("Wie lief’s?").font(.ueberschrift)
            knoepfe
            if let fundstellen = karte.fundstellen { UebenVerweisKnopf(verweis: fundstellen).font(.footnote) }
        } else {
            Button("Definition aufdecken") { aufgedeckt = true }.buttonStyle(SakuKnopf(gefuellt: true))
        }
    }

    /// 1 Nicht gewusst, 2 Teilweise, 3 Gewusst, wie in Üben.
    private var knoepfe: some View {
        // sehr große Schrift: untereinander statt drei schmaler Spalten
        let anordnung = schriftgroesse.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
        return anordnung {
            ForEach([(1, "Nicht gewusst"), (2, "Teilweise"), (3, "Gewusst")], id: \.0) { ergebnis, text in
                Button { bewerten(ergebnis, nil) } label: {
                    VStack(spacing: 2) {
                        Text("\(ergebnis)").font(.title3.weight(.semibold)).monospacedDigit()
                        Text(text).font(.subheadline)
                    }
                    .frame(maxWidth: .infinity, minHeight: 48)
                }
                .buttonStyle(SakuKnopf())
                .accessibilityLabel(text)
            }
        }
    }

    @ViewBuilder private var auswahl: some View {
        if let html = karte.definitionHtml { InhaltAnsicht(html: html) }
        if let hinweis = karte.hinweis {
            Text(hinweis).foregroundStyle(Color.sumiMittel)
        } else {
            if let frage = karte.frage { Text(frage).font(.ueberschrift) }
            VStack(spacing: 8) {
                ForEach(karte.optionen) { option in
                    Button { bewerten(nil, option.id) } label: { Text(option.name).frame(maxWidth: .infinity) }
                        .buttonStyle(SakuKnopf())
                }
            }
        }
    }
}

/// Keine Karte mehr: für heute geschafft, oder es gibt noch keine Begriffs-Karten.
private struct GrundwissenAbschluss: View {
    let abschluss: Grundwissen.Abschluss
    @Environment(Wegweiser.self) private var wegweiser

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 8) {
                Text(abschluss.titel).font(.titel)
                if let text = abschluss.text { Text(text).foregroundStyle(Color.sumiMittel) }
            }
            VStack(spacing: 8) {
                ForEach(Array(abschluss.weiter.enumerated()), id: \.offset) { nr, verweis in
                    Button { wegweiser.oeffne(verweis.pfad) } label: { Text(verweis.titel).frame(maxWidth: .infinity) }
                        .buttonStyle(SakuKnopf(gefuellt: nr == 0))
                }
            }
        }
    }
}
