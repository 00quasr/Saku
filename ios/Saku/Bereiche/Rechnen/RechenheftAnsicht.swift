import SwiftUI

/// Eine Aufgabe im Heft: was über ihr steht und die Aufgabe selbst.
struct RechenheftEintrag {
    let kopf: String
    /// Gruppe und Titel, wenn der Kopf sie nicht nennt (Probeprüfung).
    var herkunft: String?
    /// Kleine Zeile darunter (Punkte, Zeitplan); nach der Abgabe stehen dort die erreichten Punkte.
    let zeile: String
    let aufgabe: Rechnen.Aufgabe
}

/// Mehrere Rechenaufgaben gegen die Uhr auf einem Bildschirm, für Sprint und Probeprüfung: oben die Uhr, darunter die
/// Aufgaben mit ihren Feldern und der Knopf zur Abgabe; ist die Zeit um, gibt die Ansicht selbst ab. Nach der Abgabe
/// (`ergebnis`) stehen oben Punkte und Note und unter jeder Aufgabe der Rechenweg. Laden und Senden macht der Aufrufer.
struct RechenheftAnsicht<Deckblatt: View, Danach: View>: View {
    let eintraege: [RechenheftEintrag]
    /// Wann die Zeit um ist; die Uhr läuft auf dem Gerät.
    let ende: Date
    let minuten: Int
    /// Je Aufgabe die Eingaben nach Feldname.
    @Binding var eingaben: [[String: String]]
    let ergebnis: Rechnen.Sprintergebnis?
    /// Eine Abgabe ist unterwegs.
    let laeuft: Bool
    /// Warum die letzte Abgabe nicht ankam; erscheint als Meldung über dem Heft, auch wenn Saku selbst abgegeben hat.
    @Binding var abgabeFehler: String?
    /// Neben der Uhr, z. B. „Gespeichert um 12:34“.
    var stand: String?
    /// Titel der Nachfrage vor der Abgabe; ohne ihn gibt der Knopf gleich ab.
    var nachfrage: String?
    var weg = "Rechenweg"
    /// Nach der Abgabe unter jeder Aufgabe ein Knopf zu einer neuen Aufgabe derselben Art.
    var aehnliches = false
    let abgeben: () -> Void
    /// Über den Aufgaben, solange das Heft läuft.
    @ViewBuilder let deckblatt: () -> Deckblatt
    /// Im Ergebnis unter Punkten und Note: wie es weitergeht.
    @ViewBuilder let danach: () -> Danach

    @FocusState private var fokus: String?
    @State private var fragt = false

    var body: some View {
        ScrollViewReader { leser in
            ScrollView {
                VStack(alignment: .leading, spacing: 32) {
                    if let ergebnis { auswertung(ergebnis).id("ergebnis") } else { deckblatt() }
                    ForEach(Array(eintraege.enumerated()), id: \.offset) { nummer, eintrag in
                        karte(eintrag, nummer: nummer)
                    }
                    if ergebnis == nil {
                        VStack(alignment: .leading, spacing: 12) {
                            RechenKnopf(titel: "Abgeben und auswerten", laeuft: laeuft) {
                                if nachfrage == nil { abgeben() } else { fragt = true }
                            }
                            Text("Leere Felder zählen null Punkte. Läuft die Zeit ab, gibt Saku selbst ab.")
                                .font(.footnote).foregroundStyle(Color.sumiMittel)
                        }
                    }
                }
                .padding(16)
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: ergebnis) { if ergebnis != nil { withAnimation { leser.scrollTo("ergebnis", anchor: .top) } } }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if ergebnis == nil { RechenUhr(ende: ende, dauer: Double(minuten * 60), stand: stand) }
        }
        .task(id: ende) {
            // Zeit um: Saku gibt selbst ab, auch wenn die App zwischendurch im Hintergrund war
            guard ergebnis == nil else { return }
            try? await Task.sleep(for: .seconds(max(0, ende.timeIntervalSinceNow)))
            if !Task.isCancelled { abgeben() }
        }
        // Meldungen in der Mitte statt Auswahlblättern: die hingen auf dem iPad als Sprechblase irgendwo am Heft
        .alert(nachfrage ?? "", isPresented: $fragt) {
            Button("Abgeben") { abgeben() }
            Button("Weiter rechnen", role: .cancel) {}
        } message: {
            Text("Danach lässt sich nichts mehr ändern.")
        }
        // nicht als Zeile am Ende des Hefts: wer gerade oben rechnet, sähe die nicht
        .alert("Die Abgabe hat nicht geklappt", isPresented: Binding(get: { abgabeFehler != nil }, set: { if !$0 { abgabeFehler = nil } })) {
            Button("Noch einmal") { abgeben() }
            Button("Später", role: .cancel) {}
        } message: {
            Text("\(abgabeFehler ?? "") Deine Eingaben sind noch da.")
        }
    }

    private func karte(_ eintrag: RechenheftEintrag, nummer: Int) -> some View {
        let aufgabe = eintrag.aufgabe
        let teil = ergebnis.flatMap { $0.aufgaben.indices.contains(nummer) ? $0.aufgaben[nummer] : nil }
        // ein neues Heft ersetzt die Liste: nie über ihr Ende hinaus greifen
        let bindung = Binding<[String: String]>(
            get: { eingaben.indices.contains(nummer) ? eingaben[nummer] : [:] },
            set: { if eingaben.indices.contains(nummer) { eingaben[nummer] = $0 } })
        return VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(eintrag.kopf).etikett().accessibilityAddTraits(.isHeader)
                if let herkunft = eintrag.herkunft { Text(herkunft).font(.footnote).foregroundStyle(Color.sumiMittel) }
                Text(teil?.punkteText ?? eintrag.zeile).font(.footnote).monospacedDigit().foregroundStyle(Color.sumiMittel)
            }
            if let html = aufgabe.frageHtml { InhaltAnsicht(html: html) }
            if let html = aufgabe.beispieldatenHtml { RechnenAufklapper(titel: "Tabellen ansehen", html: html) }
            RechenfelderAnsicht(aufgabe: aufgabe, eingaben: bindung, ergebnis: teil?.felder, fokus: $fokus, praefix: "\(nummer)-")
            if teil == nil, aufgabe.ausfuehren, let feld = aufgabe.felder.first {
                RechenAusfuehren(aufgabe: aufgabe, eingabe: bindung.wrappedValue[feld.name] ?? "")
            }
            if let teil {
                if let html = teil.rechenwegHtml {
                    if teil.rechenwegOffen {
                        Text(weg).etikett()
                        InhaltAnsicht(html: html)
                    } else {  // volle Punkte: der Rechenweg bleibt zugeklappt
                        RechnenAufklapper(titel: weg, html: html)
                    }
                }
                if aehnliches {
                    NavigationLink(value: RechnenSeite.aufgabe(art: aufgabe.art, seed: nil)) {
                        Label("Ähnliches rechnen", systemImage: "shuffle")
                    }
                    .buttonStyle(SakuKnopf())
                }
            }
        }
    }

    private func auswertung(_ ergebnis: Rechnen.Sprintergebnis) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Ergebnis").etikett()
            Text(ergebnis.punkteText).font(.title2.weight(.semibold)).monospacedDigit()
            Text(ergebnis.noteText).font(.ueberschrift)
            Label(ergebnis.bestanden ? "Bestanden" : "Nicht bestanden", systemImage: ergebnis.bestanden ? "checkmark.seal" : "xmark.seal")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(ergebnis.bestanden ? Color.matcha : Color.beni)
            Text(ergebnis.hinweis).font(.footnote).foregroundStyle(Color.sumiMittel)
            VStack(alignment: .leading, spacing: 12) { danach() }.padding(.top, 8)
        }
        .karte()
    }
}

/// Restzeit als Balken und Zahl über dem Heft; die letzte Minute in anderer Farbe und mit anderem Zeichen.
struct RechenUhr: View {
    let ende: Date
    let dauer: TimeInterval
    var stand: String?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { takt in
            let rest = min(max(0, ende.timeIntervalSince(takt.date)), dauer)
            let sekunden = Int(rest.rounded(.up))
            let knapp = rest < 60
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 12) {
                    ProgressView(value: rest, total: dauer).tint(knapp ? Color.beni : Color.sumi)
                    Label(String(format: "%d:%02d", sekunden / 60, sekunden % 60), systemImage: knapp ? "exclamationmark.circle" : "timer")
                        .font(.headline.monospacedDigit())
                        .foregroundStyle(knapp ? Color.beni : Color.sumi)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Verbleibende Zeit")
                .accessibilityValue("\(sekunden / 60) Minuten, \(sekunden % 60) Sekunden")
                .accessibilityAddTraits(.updatesFrequently)
                if let stand { Text(stand).font(.caption).foregroundStyle(Color.sumiMittel) }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
            .background(Color.washi)
            .overlay(alignment: .bottom) { Divider().overlay(Color.linie) }
        }
    }
}

/// „Ausführen“ für SQL und Pseudocode: probiert die Eingabe auf dem Server aus und zeigt, was herauskommt. Zählt nicht als Versuch.
struct RechenAusfuehren: View {
    let aufgabe: Rechnen.Aufgabe
    let eingabe: String
    @Environment(Sitzung.self) private var sitzung
    /// Was der letzte Lauf ergeben hat, als Dokument.
    @State private var lauf: String?
    @State private var meldung: String?
    @State private var laeuft = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button { ausfuehren() } label: { Label("Ausführen", systemImage: "play").frame(maxWidth: .infinity) }
                .buttonStyle(SakuKnopf())
                .controlSize(.large)
                .disabled(laeuft)
            RechenFehlerzeile(meldung: meldung)
            if let lauf { InhaltAnsicht(html: lauf) }
        }
    }

    private func ausfuehren() {
        rechnenTastaturSchliessen()
        laeuft = true
        Task {
            defer { laeuft = false }
            do {
                let antwort: Rechnen.Laufergebnis = try await sitzung.sende("rechnen/\(aufgabe.art)/ausfuehren", Rechnen.Lauf(seed: aufgabe.seed, eingabe: eingabe))
                (meldung, lauf) = (nil, antwort.ergebnisHtml)
            } catch {
                if !abgebrochen(error) { meldung = fehlertext(error) }
            }
        }
    }
}

/// Satz des Servers oder Fehler der Verbindung, mit Zeichen und in der Fehlerfarbe; ohne Meldung nichts.
struct RechenFehlerzeile: View {
    let meldung: String?

    var body: some View {
        if let meldung {
            Label(meldung, systemImage: "exclamationmark.circle").font(.subheadline).foregroundStyle(Color.beni)
        }
    }
}

/// Der große Knopf einer Seite; solange `laeuft`, dreht sich statt des Titels das Rad und er ist gesperrt.
struct RechenKnopf: View {
    let titel: String
    let laeuft: Bool
    var gefuellt = true
    let aktion: () -> Void

    var body: some View {
        Button(action: aktion) {
            Group { if laeuft { ProgressView() } else { Text(titel) } }.frame(maxWidth: .infinity)
        }
        .buttonStyle(SakuKnopf(gefuellt: gefuellt))
        .controlSize(.large)
        .disabled(laeuft)
    }
}

extension View {
    /// Fragt nach, bevor „Zurück“ etwas Laufendes verlässt (Sprint, Probeprüfung). Solange `aktiv`, ersetzt ein eigener
    /// Knopf den von iOS, und die Wischgeste vom Rand geht nicht. `davor` läuft noch vor dem Verlassen (z. B. speichern).
    func rechenZurueckNachfrage(aktiv: Bool, titel: String, text: String, knopf: String, verwirft: Bool,
                                davor: @escaping () async -> Void = {}) -> some View {
        modifier(RechenZurueckNachfrage(aktiv: aktiv, titel: titel, text: text, knopf: knopf, verwirft: verwirft, davor: davor))
    }
}

private struct RechenZurueckNachfrage: ViewModifier {
    let aktiv: Bool
    let titel: String
    let text: String
    let knopf: String
    let verwirft: Bool
    let davor: () async -> Void
    @Environment(\.dismiss) private var schliessen
    @State private var fragt = false

    func body(content: Content) -> some View {
        content
            .navigationBarBackButtonHidden(aktiv)
            .toolbar {
                if aktiv {
                    ToolbarItem(placement: .topBarLeading) {
                        Button { fragt = true } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "chevron.backward").fontWeight(.semibold)
                                Text("Zurück")
                            }
                        }
                    }
                }
            }
            .alert(titel, isPresented: $fragt) {
                Button(knopf, role: verwirft ? .destructive : nil) {
                    Task {
                        await davor()
                        schliessen()
                    }
                }
                Button("Weiter rechnen", role: .cancel) {}
            } message: {
                Text(text)
            }
    }
}
