import SwiftUI

/// Eine Rechenaufgabe: Frage, native Felder, „Prüfen“, danach je Feld die Rückmeldung, der Rechenweg und die nächste.
struct RechenaufgabeAnsicht: View {
    /// Ohne Art: „Gemischt üben“, der Server wählt.
    let art: String?
    var seed: Int?
    @Environment(Sitzung.self) private var sitzung
    /// Bleibt, auch wenn man zum Neuladen zieht: sonst wäre die angefangene Aufgabe weg.
    @State private var erste: Rechnen.Aufgabe?

    var body: some View {
        Laden {
            try await holen()
        } inhalt: { aufgabe in
            Rechenkarte(aufgabe: aufgabe, gemischt: art == nil)
        }
        .background(Color.washi)
        .navigationTitle("Rechnen")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func holen() async throws -> Rechnen.Aufgabe {
        if let erste { return erste }
        let aufgabe: Rechnen.Aufgabe
        if let art {
            aufgabe = try await sitzung.hole("rechnen/\(art)", ["seed": seed.map { String($0) }])
        } else {
            aufgabe = try await sitzung.hole("rechnen/gemischt")
        }
        erste = aufgabe
        return aufgabe
    }
}

private struct Rechenkarte: View {
    @State var aufgabe: Rechnen.Aufgabe
    let gemischt: Bool
    @Environment(Sitzung.self) private var sitzung
    @Environment(Wegweiser.self) private var wegweiser
    @State private var eingaben: [String: String] = [:]
    @State private var ergebnis: Rechnen.Ergebnis?
    /// Satz des Servers, wenn er nicht bewertet (nichts eingetragen, SQL läuft nicht), oder ein Fehler der Verbindung.
    @State private var meldung: String?
    @State private var laeuft = false
    /// Was „Ausführen“ ergeben hat, als Dokument.
    @State private var lauf: String?
    @FocusState private var fokus: String?

    var body: some View {
        ScrollViewReader { leser in
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(aufgabe.gruppe) › \(aufgabe.artTitel)\(gemischt ? " · gemischt" : "")").etikett()
                        Text(aufgabe.titel).font(.ueberschrift).accessibilityAddTraits(.isHeader)
                    }
                    .id("kopf")
                    if let html = aufgabe.frageHtml { InhaltAnsicht(html: html) }
                    if let html = aufgabe.beispieldatenHtml {
                        RechnenAufklapper(titel: "Tabellen ansehen", html: html)
                    }
                    if ergebnis == nil, let html = aufgabe.merkblattHtml {
                        RechnenAufklapper(titel: "Merkblatt: Pseudocode und Struktogramm", html: html)
                    }
                    RechenfelderAnsicht(aufgabe: aufgabe, eingaben: $eingaben, ergebnis: ergebnis?.felder, fokus: $fokus, fertig: { pruefen() })
                        .id("felder")
                    if let ergebnis { auswertung(ergebnis) } else { aktionen }
                }
                .padding(16)
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            // die Tastatur ist zu, die Felder mit ihrer Rückmeldung stehen oben, darunter Urteil und Rechenweg
            .onChange(of: ergebnis) { if ergebnis != nil { withAnimation { leser.scrollTo("felder", anchor: .top) } } }
            .onChange(of: aufgabe) { leser.scrollTo("kopf", anchor: .top) }
        }
        .navigationTitle(aufgabe.artTitel)
    }

    private var aktionen: some View {
        VStack(alignment: .leading, spacing: 12) {
            if aufgabe.ausfuehren {
                Button { ausfuehren() } label: { Label("Ausführen", systemImage: "play").frame(maxWidth: .infinity) }
                    .buttonStyle(SakuKnopf())
                if let lauf { InhaltAnsicht(html: lauf) }
            }
            fehlerzeile
            Button { pruefen() } label: { Text("Prüfen").frame(maxWidth: .infinity) }
                .buttonStyle(SakuKnopf(gefuellt: true))
            Button { pruefen(aufgeben: true) } label: { Text("Rechenweg zeigen").frame(maxWidth: .infinity) }
                .buttonStyle(SakuKnopf())
            Text(aufgabe.ausfuehren ? "„Rechenweg zeigen“ zählt als nicht gelöst."
                 : "Komma oder Punkt, die Einheit darf dahinter stehen. „Rechenweg zeigen“ zählt als nicht gelöst.")
                .font(.footnote).foregroundStyle(Color.sumiMittel)
        }
        .controlSize(.large)
        .disabled(laeuft)
    }

    @ViewBuilder private var fehlerzeile: some View {
        if let meldung {
            Label(meldung, systemImage: "exclamationmark.circle").font(.subheadline).foregroundStyle(Color.beni)
        }
    }

    private func auswertung(_ ergebnis: Rechnen.Ergebnis) -> some View {
        // Farbe nur am Zeichen, der Satz bleibt Tusche: 3 richtig, 2 teilweise, 1 falsch, 0 aufgegeben
        let (zeichen, farbe): (String, Color) = switch ergebnis.stufe {
        case 3: ("checkmark.circle.fill", .matcha)
        case 2: ("circle.lefthalf.filled", .yamabuki)
        case 1: ("xmark.circle.fill", .beni)
        default: ("text.book.closed", .sumiMittel)
        }
        return VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: zeichen).foregroundStyle(farbe).accessibilityHidden(true)
                    Text(ergebnis.urteil)
                }
                .font(.ueberschrift)
                if let hinweis = ergebnis.hinweis { Text(hinweis).font(.footnote).foregroundStyle(Color.sumiMittel) }
            }
            if let html = ergebnis.auswertungHtml { InhaltAnsicht(html: html) }
            if let html = ergebnis.rechenwegHtml {
                Text("Rechenweg").etikett().accessibilityAddTraits(.isHeader)
                InhaltAnsicht(html: html)
            }
            if let verweis = ergebnis.inPruefungen {
                Button { wegweiser.oeffne(verweis.ziel) } label: {
                    Label("\(verweis.text) · üben", systemImage: "arrow.right.circle").multilineTextAlignment(.leading)
                }
                .font(.subheadline)
                .frame(minHeight: 44)
            }
            if let html = ergebnis.formelnHtml {
                RechnenAufklapper(titel: "Formeln: \(aufgabe.artTitel)", html: html)
            }
            fehlerzeile
            Button { naechste() } label: { Text("Nächste Aufgabe").frame(maxWidth: .infinity) }
                .buttonStyle(SakuKnopf(gefuellt: true))
                .controlSize(.large)
                .disabled(laeuft)
        }
    }

    private func pruefen(aufgeben: Bool = false) {
        guard !laeuft, ergebnis == nil else { return }
        rechnenTastaturSchliessen()
        laeuft = true
        Task {
            defer { laeuft = false }
            do {
                let versuch = Rechnen.Versuch(seed: aufgabe.seed, start: aufgabe.start, eingaben: aufgabe.eingaben(eingaben), aufgeben: aufgeben)
                let neu: Rechnen.Ergebnis = try await sitzung.sende("rechnen/\(aufgabe.art)/pruefen", versuch)
                meldung = nil
                ergebnis = neu
                AccessibilityNotification.Announcement(neu.urteil).post()
            } catch {
                if !abgebrochen(error) { meldung = fehlertext(error) }
            }
        }
    }

    /// SQL oder Pseudocode ausprobieren; zählt nicht als Versuch.
    private func ausfuehren() {
        guard let feld = aufgabe.felder.first else { return }
        rechnenTastaturSchliessen()
        laeuft = true
        Task {
            defer { laeuft = false }
            do {
                let antwort: Rechnen.Laufergebnis = try await sitzung.sende("rechnen/\(aufgabe.art)/ausfuehren", Rechnen.Lauf(seed: aufgabe.seed, eingabe: eingaben[feld.name] ?? ""))
                meldung = nil
                lauf = antwort.ergebnisHtml
            } catch {
                if !abgebrochen(error) { meldung = fehlertext(error) }
            }
        }
    }

    private func naechste() {
        laeuft = true
        Task {
            defer { laeuft = false }
            do {
                let neu: Rechnen.Aufgabe = try await sitzung.hole(gemischt ? "rechnen/gemischt" : "rechnen/\(aufgabe.art)")
                (eingaben, ergebnis, meldung, lauf) = ([:], nil, nil, nil)
                aufgabe = neu
            } catch {
                if !abgebrochen(error) { meldung = fehlertext(error) }
            }
        }
    }
}

/// Aufklappbares Dokument (Beispieldaten, Merkblatt, Formeln, Rechenweg); die Zeile zum Antippen ist mindestens 44 pt hoch.
struct RechnenAufklapper: View {
    let titel: String
    let html: String

    var body: some View {
        DisclosureGroup {
            InhaltAnsicht(html: html)
        } label: {
            Text(titel).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
        }
    }
}
