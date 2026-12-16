import SwiftUI

/// Eine Rechenaufgabe: Frage, native Felder, „Prüfen“, danach je Feld die Rückmeldung, der Rechenweg und die nächste.
struct RechenaufgabeAnsicht: View {
    /// Ohne Art: „Gemischt üben“, der Server wählt.
    let art: String?
    var seed: Int?
    /// Die erste Aufgabe steht fest, die nächsten wählt der Server wie bei „Gemischt üben“ (`/rechnen/subnetz?seed=5&gemischt=1`).
    var gemischt = false
    @Environment(Sitzung.self) private var sitzung
    /// Bleibt, auch wenn man zum Neuladen zieht: sonst wäre die angefangene Aufgabe weg.
    @State private var erste: Rechnen.Aufgabe?

    var body: some View {
        Laden {
            try await holen()
        } inhalt: { aufgabe in
            Rechenkarte(aufgabe: aufgabe, gemischt: gemischt || art == nil)
        }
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
    @FocusState private var fokus: String?

    var body: some View {
        ScrollViewReader { leser in
            SakuSeite(titel: aufgabe.artTitel) {
                SakuKopf(bild: "keiko", kanji: "算", wort: aufgabe.gruppe, titel: aufgabe.artTitel, schmal: true) {
                    if gemischt { Text("gemischt").kleinGedaempft() }
                }
                .id("kopf")
                Text(aufgabe.titel).font(.ueberschrift).accessibilityAddTraits(.isHeader)
                if let html = aufgabe.frageHtml { InhaltAnsicht(html: html) }
                if let html = aufgabe.beispieldatenHtml {
                    RechnenAufklapper(titel: "Tabellen ansehen", html: html)
                }
                RechenfelderAnsicht(aufgabe: aufgabe, eingaben: $eingaben, ergebnis: ergebnis?.felder, fokus: $fokus, fertig: { pruefen() })
                    .id("felder")
                if let ergebnis {
                    auswertung(ergebnis).transition(.tusche)
                } else {
                    if aufgabe.ausfuehren, let feld = aufgabe.felder.first {
                        RechenAusfuehren(aufgabe: aufgabe, eingabe: eingaben[feld.name] ?? "")
                            .id("\(aufgabe.art)-\(aufgabe.seed)")  // die nächste Aufgabe beginnt ohne das Ergebnis der vorigen
                    }
                    // unter dem Editor, wie die Aufgabe es ankündigt
                    if let html = aufgabe.merkblattHtml {
                        RechnenAufklapper(titel: "Merkblatt: Pseudocode und Struktogramm", html: html)
                    }
                    Text(aufgabe.ausfuehren ? "„Rechenweg zeigen“ zählt als nicht gelöst."
                         : "Komma oder Punkt, die Einheit darf dahinter stehen. „Rechenweg zeigen“ zählt als nicht gelöst.")
                        .kleinGedaempft()
                }
            }
            .scrollDismissesKeyboard(.interactively)
            // die Tastatur ist zu, die Felder mit ihrer Rückmeldung stehen oben, darunter Urteil und Rechenweg
            .onChange(of: ergebnis) { if ergebnis != nil { bewegt { leser.scrollTo("felder", anchor: .top) } } }
            .onChange(of: aufgabe) { leser.scrollTo("kopf", anchor: .top) }
        }
        // unten fest: sonst läge „Prüfen“ unter der Reiterleiste oder hinter der Tastatur
        .safeAreaInset(edge: .bottom, spacing: 0) {
            SakuLeiste {
                if let meldung { SakuHinweis(meldung, art: .fehler) }
                if ergebnis == nil {
                    HStack(spacing: 8) {
                        // der Editor für SQL und Pseudocode hat kein „Fertig“; die anderen Felder schließen mit ihrer Eingabetaste
                        if aufgabe.ausfuehren { SakuTastaturFertig() }
                        Button("Rechenweg zeigen") { pruefen(aufgeben: true) }.buttonStyle(SakuKnopf()).disabled(laeuft)
                        RechenKnopf(titel: "Prüfen", laeuft: laeuft) { pruefen() }
                    }
                } else {
                    RechenKnopf(titel: "Nächste Aufgabe", laeuft: laeuft, aktion: naechste)
                }
            }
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
        return VStack(alignment: .leading, spacing: SakuMass.rand) {
            Color.linie.frame(height: 1)
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: zeichen).foregroundStyle(farbe).accessibilityHidden(true)
                    Text(ergebnis.urteil)
                }
                .font(.ueberschrift)
                if let hinweis = ergebnis.hinweis { Text(hinweis).kleinGedaempft() }
            }
            if let html = ergebnis.auswertungHtml { InhaltAnsicht(html: html) }
            if let html = ergebnis.rechenwegHtml {
                SakuAbschnitt("Rechenweg") { InhaltAnsicht(html: html) }
            }
            if let html = ergebnis.formelnHtml {
                RechnenAufklapper(titel: "Formeln: \(aufgabe.artTitel)", html: html)
            }
            if let verweis = ergebnis.inPruefungen {
                Button("\(verweis.text) · üben") { wegweiser.oeffne(verweis.ziel) }.buttonStyle(.verweis).font(.subheadline)
            }
        }
    }

    private func pruefen(aufgeben: Bool = false) {
        guard !laeuft, ergebnis == nil else { return }
        sakuTastaturSchliessen()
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

    private func naechste() {
        laeuft = true
        Task {
            defer { laeuft = false }
            do {
                let neu: Rechnen.Aufgabe = try await sitzung.hole(gemischt ? "rechnen/gemischt" : "rechnen/\(aufgabe.art)")
                (eingaben, ergebnis, meldung) = ([:], nil, nil)
                aufgabe = neu
            } catch {
                if !abgebrochen(error) { meldung = fehlertext(error) }
            }
        }
    }
}

/// Aufklappbares Dokument (Beispieldaten, Merkblatt, Formeln, Rechenweg) in einer Fläche; die Zeile zum Antippen ist
/// mindestens 44 pt hoch.
struct RechnenAufklapper: View {
    let titel: String
    let html: String
    @State private var offen = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { bewegt { offen.toggle() } } label: {
                HStack(spacing: 12) {
                    Text(titel).foregroundStyle(Color.sumi).multilineTextAlignment(.leading)
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.down").font(.footnote.weight(.semibold)).foregroundStyle(Color.sumiMittel)
                        .rotationEffect(.degrees(offen ? 180 : 0)).accessibilityHidden(true)
                }
                .zeile()
            }
            .buttonStyle(.zeile)
            .accessibilityValue(offen ? "eingeblendet" : "ausgeblendet")
            if offen {
                Color.linie.frame(height: 1)
                InhaltAnsicht(html: html).padding(SakuMass.rand).transition(.opacity)
            }
        }
        .flaeche()
    }
}
