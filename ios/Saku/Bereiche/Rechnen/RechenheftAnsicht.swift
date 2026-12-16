import SwiftUI

/// Eine Aufgabe im Heft: was über ihr steht und die Aufgabe selbst.
struct RechenheftEintrag {
    /// „1. Aufgabe (7 Punkte)“, „Aufgabe 1“
    let kopf: String
    /// Kleine Zeile darunter (Punkte, Zeitplan); nach der Abgabe stehen dort die erreichten Punkte.
    let zeile: String
    let aufgabe: Rechnen.Aufgabe
}

/// Was „Zurück“ fragt, solange das Heft läuft.
struct RechenheftNachfrage {
    let titel: String
    let text: String
    let knopf: String
    /// Die Eingaben sind danach weg.
    let verwirft: Bool
    /// Läuft noch vor dem Verlassen (z. B. speichern).
    var davor: () async -> Void = {}
}

/// Mehrere Rechenaufgaben gegen die Uhr als Heft, für Sprint und Probeprüfung: oben die Uhr, eine Aufgabe je Seite, unten
/// die Leiste zum Blättern; die Übersicht listet alle Aufgaben und gibt ab. Ist die Zeit um, gibt die Ansicht selbst ab.
/// Nach der Abgabe (`ergebnis`) trägt die Übersicht Punkte, Note und Stempel, jede Seite ihren Rechenweg. Eine Seite statt
/// einer langen Liste: jedes Inhalts-Dokument ist eine eigene Web-Ansicht, zwölf bis vierundzwanzig davon wären zu viel.
/// Laden und Senden macht der Aufrufer.
struct RechenheftAnsicht<Deckblatt: View, Danach: View>: View {
    /// Name des Hefts für Kopf und Navigationsleiste.
    let titel: String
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
    /// Ein neues Heft beginnt mit der ersten Aufgabe statt mit der Übersicht (Sprint: die Uhr läuft schon).
    var gleichLos = false
    let zurueck: RechenheftNachfrage
    let abgeben: () -> Void
    /// Auf der Übersicht über den Aufgaben, solange das Heft läuft.
    @ViewBuilder let deckblatt: () -> Deckblatt
    /// Im Ergebnis unter Punkten und Note: wie es weitergeht.
    @ViewBuilder let danach: () -> Danach

    /// nil: die Übersicht, sonst die Aufgabe an dieser Stelle.
    @State private var seite: Int?
    @FocusState private var fokus: String?
    @State private var fragt = false

    var body: some View {
        Group {
            if let seite, eintraege.indices.contains(seite) {
                aufgabe(eintraege[seite], nummer: seite)
            } else {
                uebersicht
            }
        }
        .safeAreaInset(edge: .top, spacing: ergebnis == nil ? SakuMass.rand : 0) {
            if ergebnis == nil { SakuUhr(ende: ende, dauer: Double(minuten * 60), stand: stand) }
        }
        // ein neues Heft (auch „Neuer Sprint“ aus dem Ergebnis) hat eine neue Uhr
        .onChange(of: ende, initial: true) { seite = gleichLos && ergebnis == nil ? 0 : nil }
        // abgegeben: Punkte, Note und Stempel stehen auf der Übersicht
        .onChange(of: ergebnis) { if ergebnis != nil { seite = nil } }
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
            Text("\(bearbeitet) von \(eintraege.count) Aufgaben sind bearbeitet. Danach lässt sich nichts mehr ändern.")
        }
        // nicht als Zeile am Ende des Hefts: wer gerade in einer Aufgabe rechnet, sähe die nicht
        .alert("Die Abgabe hat nicht geklappt", isPresented: Binding(get: { abgabeFehler != nil }, set: { if !$0 { abgabeFehler = nil } })) {
            Button("Noch einmal") { abgeben() }
            Button("Später", role: .cancel) {}
        } message: {
            Text("\(abgabeFehler ?? "") Deine Eingaben sind noch da.")
        }
    }

    private func teil(_ nummer: Int) -> Rechnen.Sprintergebnis.Aufgabe? {
        ergebnis.flatMap { $0.aufgaben.indices.contains(nummer) ? $0.aufgaben[nummer] : nil }
    }

    /// Eine Aufgabe gilt als bearbeitet, sobald in einem ihrer Felder etwas steht.
    private func bearbeitet(_ nummer: Int) -> Bool {
        eingaben.indices.contains(nummer) && eingaben[nummer].values.contains { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    private var bearbeitet: Int { eintraege.indices.filter(bearbeitet).count }

    // MARK: Übersicht

    private var uebersicht: some View {
        SakuSeite(titel: titel) {
            SakuKopf(bild: "keiko", kanji: "算", wort: "Rechnen", titel: titel, schmal: true)
            if let ergebnis { auswertung(ergebnis).transition(.tusche) } else { deckblatt() }
            SakuAbschnitt("Aufgaben", zusatz: ergebnis == nil ? "\(bearbeitet) von \(eintraege.count) bearbeitet" : nil) {
                SakuGruppe {
                    ForEach(Array(eintraege.enumerated()), id: \.offset) { nummer, eintrag in
                        Button { seite = nummer } label: { zeile(eintrag, nummer: nummer) }.buttonStyle(.zeile)
                    }
                }
            }
            .padding(.top, 8)
            if ergebnis == nil {
                RechenKnopf(titel: "Abgeben und auswerten", laeuft: laeuft) {
                    if nachfrage == nil { abgeben() } else { fragt = true }
                }
                Text("Leere Felder zählen null Punkte. Läuft die Zeit ab, gibt Saku selbst ab.").kleinGedaempft()
            }
        }
        .id(ergebnis != nil)  // nach der Abgabe von oben: dort stehen Punkte, Note und Stempel
        .rechenZurueckNachfrage(aktiv: ergebnis == nil, zurueck)
    }

    private func zeile(_ eintrag: RechenheftEintrag, nummer: Int) -> some View {
        let fertig = bearbeitet(nummer)
        return SakuZeile("\(nummer + 1). \(eintrag.aufgabe.artTitel)",
                         text: teil(nummer)?.punkteText ?? "\(eintrag.zeile) · \(fertig ? "bearbeitet" : "offen")") {
            if let teil = teil(nummer) {
                // alle Felder richtig, ein Teil oder keins: Zeichen und Farbe, die Punkte stehen als Text daneben
                let richtig = teil.felder.filter(\.richtig).count
                Image(systemName: richtig == teil.felder.count ? "checkmark" : richtig > 0 ? "circle.lefthalf.filled" : "xmark")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(richtig == teil.felder.count ? Color.matcha : richtig > 0 ? Color.yamabuki : Color.beni)
                    .frame(width: 20).accessibilityHidden(true)
            } else {
                Circle().fill(fertig ? Color.sumi : Color.clear)
                    .overlay(Circle().strokeBorder(fertig ? Color.sumi : Color.sumiMittel, lineWidth: 1.5))
                    .frame(width: 10, height: 10).frame(width: 20).accessibilityHidden(true)
            }
        }
    }

    private func auswertung(_ ergebnis: Rechnen.Sprintergebnis) -> some View {
        VStack(alignment: .leading, spacing: SakuMass.rand) {
            HStack(alignment: .top, spacing: SakuMass.rand) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Ergebnis").etikett()
                    Text(ergebnis.punkteText).font(.system(.title2, weight: .light)).monospacedDigit()
                    // der Stempel steht nie allein: daneben der deutsche Satz
                    Text(ergebnis.noteText).font(.ueberschrift)
                    Text(ergebnis.hinweis).kleinGedaempft()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                SakuStempel(bestanden: ergebnis.bestanden)
            }
            danach()
        }
        .karte()
    }

    // MARK: Aufgabe

    private func aufgabe(_ eintrag: RechenheftEintrag, nummer: Int) -> some View {
        let aufgabe = eintrag.aufgabe
        let teil = teil(nummer)
        // ein neues Heft ersetzt die Liste: nie über ihr Ende hinaus greifen
        let bindung = Binding<[String: String]>(
            get: { eingaben.indices.contains(nummer) ? eingaben[nummer] : [:] },
            set: { if eingaben.indices.contains(nummer) { eingaben[nummer] = $0 } })
        return SakuSeite(titel: titel) {
            VStack(alignment: .leading, spacing: 4) {
                // schon großgeschrieben: `etikett()` misst sonst den kleinen Text und kürzt, wenn die Versalien eine Zeile mehr brauchen
                Text("\(eintrag.kopf) · \(aufgabe.gruppe)".uppercased()).etikett().accessibilityLabel("\(eintrag.kopf), \(aufgabe.gruppe)")
                Text(aufgabe.artTitel).font(.ueberschrift).accessibilityAddTraits(.isHeader)
                Text(teil?.punkteText ?? eintrag.zeile).kleinGedaempft()
            }
            .padding(.top, ergebnis == nil ? 0 : 8)  // ohne Uhr steht der Kopf sonst dicht unter der Leiste
            if let html = aufgabe.frageHtml { InhaltAnsicht(html: html) }
            if let html = aufgabe.beispieldatenHtml { RechnenAufklapper(titel: "Tabellen ansehen", html: html) }
            RechenfelderAnsicht(aufgabe: aufgabe, eingaben: bindung, ergebnis: teil?.felder, fokus: $fokus, praefix: "\(nummer)-")
            if teil == nil, aufgabe.ausfuehren, let feld = aufgabe.felder.first {
                RechenAusfuehren(aufgabe: aufgabe, eingabe: bindung.wrappedValue[feld.name] ?? "")
            }
            if teil == nil, let html = aufgabe.merkblattHtml {
                RechnenAufklapper(titel: "Merkblatt: Pseudocode und Struktogramm", html: html)
            }
            if let teil {
                if let html = teil.rechenwegHtml {
                    if teil.rechenwegOffen {
                        SakuAbschnitt(weg) { InhaltAnsicht(html: html) }
                    } else {  // volle Punkte: der Rechenweg bleibt zugeklappt
                        RechnenAufklapper(titel: weg, html: html)
                    }
                }
                if aehnliches {
                    NavigationLink("Ähnliches rechnen", value: RechnenSeite.aufgabe(art: aufgabe.art, seed: nil)).buttonStyle(SakuKnopf())
                }
            }
        }
        .id(nummer)  // jede Aufgabe beginnt oben und mit frischen Ansichten
        .scrollDismissesKeyboard(.interactively)
        .zurueckZurUebersicht { blaettere(nil) }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            // vor der ersten und nach der letzten Aufgabe liegt die Übersicht: dort wird abgegeben
            SakuBlaettern(titel: "Aufgabe \(nummer + 1) von \(eintraege.count)") {
                blaettere(nummer > 0 ? nummer - 1 : nil)
            } weiter: {
                blaettere(nummer + 1 < eintraege.count ? nummer + 1 : nil)
            } uebersicht: {
                blaettere(nil)
            }
        }
    }

    private func blaettere(_ ziel: Int?) {
        sakuTastaturSchliessen()
        seite = ziel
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
                .disabled(laeuft)
            if let meldung { SakuHinweis(meldung, art: .fehler) }
            if let lauf { InhaltAnsicht(html: lauf).transition(.tusche) }
        }
    }

    private func ausfuehren() {
        sakuTastaturSchliessen()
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

/// Der große Knopf einer Seite; solange `laeuft`, dreht sich statt des Titels das Rad und er ist gesperrt.
struct RechenKnopf: View {
    let titel: String
    let laeuft: Bool
    var gefuellt = true
    let aktion: () -> Void

    var body: some View {
        Button(action: aktion) {
            Group { if laeuft { ProgressView().tint(Color.sumiMittel) } else { Text(titel) } }.frame(maxWidth: .infinity)
        }
        .buttonStyle(SakuKnopf(gefuellt: gefuellt))
        .disabled(laeuft)
    }
}

extension View {
    /// Fragt nach, bevor „Zurück“ etwas Laufendes verlässt (Sprint, Probeprüfung). Solange `aktiv`, ersetzt ein eigener
    /// Knopf den von iOS, und die Wischgeste vom Rand geht nicht.
    func rechenZurueckNachfrage(aktiv: Bool, _ frage: RechenheftNachfrage) -> some View {
        modifier(RechenZurueckNachfrage(aktiv: aktiv, frage: frage))
    }
}

private struct RechenZurueckNachfrage: ViewModifier {
    let aktiv: Bool
    let frage: RechenheftNachfrage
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
            .alert(frage.titel, isPresented: $fragt) {
                Button(frage.knopf, role: frage.verwirft ? .destructive : nil) {
                    Task {
                        await frage.davor()
                        schliessen()
                    }
                }
                Button("Weiter rechnen", role: .cancel) {}
            } message: {
                Text(frage.text)
            }
    }
}
