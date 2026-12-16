import SwiftUI

/// Verlauf: oben der Wochenrückblick, darunter alle Bewertungen nach Tagen, neueste zuerst. Ein Tipp öffnet die
/// Teilaufgabe in Üben.
struct VerlaufAnsicht: View {
    @Environment(Sitzung.self) private var sitzung
    /// Filter nach Ergebnis: 1, 2, 3 oder nil für alle.
    @State private var ergebnis: Int?

    var body: some View {
        Laden(kennung: ergebnis) { [ergebnis] in
            try await sitzung.hole("keiko/verlauf", ["ergebnis": ergebnis.map(String.init)]) as Verlauf
        } inhalt: { erste in
            VerlaufListe(erste: erste, ergebnis: $ergebnis)
        }
        .background(Color.washi)
        .navigationTitle("Verlauf")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Die erste Seite vom Server und was mit „Ältere laden“ dazugekommen ist.
private struct VerlaufListe: View {
    private let erste: Verlauf
    @Binding private var ergebnis: Int?
    @Environment(Sitzung.self) private var sitzung
    @State private var verlauf: Verlauf
    @State private var laeuft = false
    @State private var fehler: String?

    init(erste: Verlauf, ergebnis: Binding<Int?>) {
        self.erste = erste
        _ergebnis = ergebnis
        _verlauf = State(initialValue: erste)
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 24) {
                if let rueckblick = verlauf.rueckblick { VerlaufWoche(rueckblick: rueckblick) }
                if !verlauf.filter.isEmpty { filter }
                if let leer = verlauf.leer { Text(leer).foregroundStyle(Color.sumiMittel) }
                ForEach(verlauf.tage, id: \.datum) { tag in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(tag.name).font(.ueberschrift).accessibilityAddTraits(.isHeader)
                        Text(tag.summe).kleinGedaempft().accessibilityLabel(tag.summeVorlesen)
                        ForEach(Array(tag.bewertungen.enumerated()), id: \.offset) { _, bewertung in
                            Divider().overlay(Color.linie)
                            VerlaufZeile(bewertung: bewertung)
                        }
                    }
                }
                if verlauf.naechsteSeite != nil {
                    HStack(spacing: 12) {
                        Button("Ältere laden") { aeltereLaden() }.buttonStyle(SakuKnopf())
                        if laeuft { ProgressView() }
                    }
                    .disabled(laeuft)
                }
                if let fehler { Label(fehler, systemImage: "exclamationmark.triangle").font(.footnote).foregroundStyle(Color.beni) }
            }
            .padding(16)
            .frame(maxWidth: 760, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        // frisch vom Server (Reiter wieder geöffnet, zum Neuladen gezogen): wieder von vorn, wenn sich etwas getan hat
        .onChange(of: erste) { verlauf = erste }
    }

    /// Alle, ✗ Nicht gewusst, ~ Teilweise, ✓ Gewusst, je mit Anzahl; der gewählte ist gefüllt.
    private var filter: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(verlauf.filter, id: \.titel) { eintrag in
                    Button { ergebnis = eintrag.ergebnis } label: {
                        Text([eintrag.zeichen, eintrag.titel, "· \(eintrag.anzahl)"].compactMap { $0 }.joined(separator: " ")).monospacedDigit()
                    }
                    .buttonStyle(SakuKnopf(gefuellt: eintrag.gewaehlt))
                    .accessibilityLabel("\(eintrag.titel), \(eintrag.anzahl)")
                    .accessibilityAddTraits(eintrag.gewaehlt ? .isSelected : [])
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Nach Ergebnis filtern")
    }

    private func aeltereLaden() {
        guard !laeuft, let seite = verlauf.naechsteSeite else { return }
        laeuft = true
        Task {
            defer { laeuft = false }
            do {
                let aeltere: Verlauf = try await sitzung.hole("keiko/verlauf", ["ergebnis": ergebnis.map(String.init), "seite": String(seite)])
                verlauf.anhaengen(aeltere)
                fehler = nil
            } catch {
                if !abgebrochen(error) { fehler = fehlertext(error) }
            }
        }
    }
}

/// Eine Bewertung: Zeichen für das Ergebnis (nie nur Farbe), Teilaufgabe, wann, wie viele Punkte und von wem.
private struct VerlaufZeile: View {
    let bewertung: Verlauf.Bewertung
    @Environment(Wegweiser.self) private var wegweiser

    var body: some View {
        if let pfad = bewertung.pfad {
            Button { wegweiser.oeffne(pfad) } label: { inhalt(pfeil: true) }
                .buttonStyle(.plain)
                .accessibilityHint("Öffnet die Teilaufgabe in Üben.")
        } else {
            inhalt(pfeil: false).accessibilityElement(children: .combine)
        }
    }

    private func inhalt(pfeil: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(bewertung.zeichen).fontWeight(.semibold)
                .foregroundStyle([1: Color.beni, 2: .yamabukiText, 3: .matcha][bewertung.ergebnis] ?? .sumi)
                .frame(minWidth: 20)
                .accessibilityLabel(bewertung.wort)
            VStack(alignment: .leading, spacing: 2) {
                Text(bewertung.kennung).multilineTextAlignment(.leading)
                Text([bewertung.uhrzeit, bewertung.bereich, bewertung.punkte.map { "\($0) Punkte" }, bewertung.quelle]
                    .compactMap { $0 }.joined(separator: " · "))
                    .kleinGedaempft().multilineTextAlignment(.leading)
            }
            Spacer()
            if pfeil { Image(systemName: "chevron.right").foregroundStyle(Color.sumiMittel).accessibilityHidden(true) }
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
}

/// Wochenrückblick wie auf Heute: Zahlen der letzten sieben Tage, stärkstes und schwächstes Thema als Sprung in die Runde.
private struct VerlaufWoche: View {
    let rueckblick: Heute.Rueckblick

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                HeuteEtikett(kanji: "週", text: "Diese Woche")
                Spacer()
                Text("letzte 7 Tage").kleinGedaempft()
            }
            ForEach(rueckblick.zahlen, id: \.text) { zahl in
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(zahl.zahl).font(.title3).monospacedDigit()
                    Text(zahl.text)
                    if let zusatz = zahl.zusatz { Text(zusatz).kleinGedaempft() }
                }
                .accessibilityElement(children: .combine)
            }
            if let thema = rueckblick.staerkstes { sprung("Stärkstes Thema", thema) }
            if let thema = rueckblick.schwaechstes { sprung("Schwächstes Thema", thema) }
        }
        .karte()
    }

    private func sprung(_ titel: String, _ thema: Heute.Rueckblick.Thema) -> some View {
        UebenVerweisKnopf(verweis: UebenVerweis(titel: "\(titel): \(thema.name) · \(thema.text)", pfad: thema.pfad))
    }
}
