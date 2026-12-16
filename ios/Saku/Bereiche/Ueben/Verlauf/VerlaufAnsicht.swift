import SwiftUI

/// Verlauf: oben der Wochenrückblick, darunter alle Bewertungen nach Tagen, neueste zuerst. Ein Tipp öffnet die
/// Teilaufgabe in Üben.
struct VerlaufAnsicht: View {
    @Environment(Sitzung.self) private var sitzung
    /// Filter nach Ergebnis: 1, 2, 3 oder nil für alle.
    @State private var ergebnis: Int?

    var body: some View {
        // den Filter wechselt die Liste selbst: Kopf, Rückblick und Chips bleiben dabei stehen
        Laden {
            try await sitzung.hole("keiko/verlauf", ["ergebnis": ergebnis.map(String.init)]) as Verlauf
        } inhalt: { erste in
            VerlaufListe(erste: erste, ergebnis: $ergebnis)
        }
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
        SakuSeite(titel: "Verlauf") {
            SakuKopf(bild: "keiko", kanji: "稽古", wort: "Üben", titel: "Verlauf", schmal: true)
            if let rueckblick = verlauf.rueckblick { VerlaufWoche(rueckblick: rueckblick) }
            if !verlauf.filter.isEmpty { filter }
            if let leer = verlauf.leer { Text(leer).foregroundStyle(Color.sumiMittel) }
            ForEach(verlauf.tage, id: \.datum) { tag in
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tag.name).font(.ueberschrift).accessibilityAddTraits(.isHeader)
                        Text(tag.summe).kleinGedaempft().accessibilityLabel(tag.summeVorlesen)
                    }
                    SakuGruppe {
                        ForEach(Array(tag.bewertungen.enumerated()), id: \.offset) { _, bewertung in
                            VerlaufZeile(bewertung: bewertung)
                        }
                    }
                }
                .padding(.top, 8)
            }
            if verlauf.naechsteSeite != nil {
                Button("Ältere laden") { laden(seite: verlauf.naechsteSeite) }.buttonStyle(SakuKnopf()).disabled(laeuft)
            }
            if let fehler { SakuHinweis(fehler, art: .fehler) }
        }
        .onChange(of: ergebnis) { laden(seite: nil) }
        // frisch vom Server (Reiter wieder geöffnet, zum Neuladen gezogen): wieder von vorn, wenn sich etwas getan hat
        .onChange(of: erste) { verlauf = erste }
    }

    /// Alle, ✗ Nicht gewusst, ~ Teilweise, ✓ Gewusst, je mit Anzahl.
    private var filter: some View {
        UebenFluss(abstand: 8, zeilenabstand: 0) {
            ForEach(verlauf.filter, id: \.titel) { eintrag in
                SakuChip(titel: [eintrag.zeichen, eintrag.titel, "· \(eintrag.anzahl)"].compactMap { $0 }.joined(separator: " "),
                         aktiv: eintrag.ergebnis == ergebnis) { ergebnis = eintrag.ergebnis }
                    .accessibilityLabel("\(eintrag.titel), \(eintrag.anzahl)")
            }
        }
        .padding(.vertical, -4)  // die Tippfläche der Chips ist höher als ihre Form
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Nach Ergebnis filtern")
    }

    /// Die erste Seite zum gewählten Filter (`seite` nil) oder ältere dazu.
    private func laden(seite: Int?) {
        let filter = ergebnis
        laeuft = true
        Task {
            do {
                let geladen: Verlauf = try await sitzung.hole("keiko/verlauf", ["ergebnis": filter.map(String.init), "seite": seite.map(String.init)])
                guard filter == ergebnis else { return }  // inzwischen ein anderer Filter: dessen Aufruf läuft schon
                if seite == nil { verlauf = geladen } else { verlauf.anhaengen(geladen) }
                fehler = nil
            } catch {
                guard filter == ergebnis else { return }
                if !abgebrochen(error) { fehler = fehlertext(error) }
            }
            laeuft = false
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
                .buttonStyle(.zeile)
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
                Text(bewertung.kennung).foregroundStyle(Color.sumi)
                // umbrechen darf die Zeile nur nach einem Trennpunkt: nicht mitten in „5 / 6 Punkte“ und nie mit dem Punkt vorn
                Text([bewertung.uhrzeit, bewertung.bereich, bewertung.punkte.map { "\($0) Punkte".replacingOccurrences(of: " ", with: "\u{00A0}") },
                      bewertung.quelle].compactMap { $0 }.joined(separator: "\u{00A0}· "))
                    .kleinGedaempft()
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 8)
            if pfeil {
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Color.sumiMittel).accessibilityHidden(true)
            }
        }
        .zeile()
        .contentShape(Rectangle())
    }
}

/// Wochenrückblick wie auf Heute: Zahlen der letzten sieben Tage, stärkstes und schwächstes Thema als Sprung in die Runde.
private struct VerlaufWoche: View {
    let rueckblick: Heute.Rueckblick
    @Environment(Wegweiser.self) private var wegweiser

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SakuAbschnitt("Diese Woche", kanji: "週", zusatz: "letzte 7 Tage") {
                ForEach(rueckblick.zahlen, id: \.text) { zahl in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(zahl.zahl).font(.system(.title2, weight: .light)).monospacedDigit()
                        Text(zahl.text)
                        if let zusatz = zahl.zusatz { Text(zusatz).kleinGedaempft() }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(SakuMass.rand)
            if let thema = rueckblick.staerkstes { sprung("Stärkstes Thema", thema) }
            if let thema = rueckblick.schwaechstes { sprung("Schwächstes Thema", thema) }
        }
        .flaeche()
    }

    @ViewBuilder private func sprung(_ titel: String, _ thema: Heute.Rueckblick.Thema) -> some View {
        Color.linie.frame(height: 1)
        Button { wegweiser.oeffne(thema.pfad) } label: { SakuZeile("\(titel): \(thema.name)", text: thema.text) }.buttonStyle(.zeile)
    }
}
