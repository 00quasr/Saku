import SwiftUI

/// Übersicht des Bereichs Prüfung: laufende Simulation, Bereiche zum Starten, Hochrechnung der Abschlussprüfung, Verlauf.
struct PruefungUebersicht: View {
    let geladen: Pruefung.Uebersicht
    /// Nach eigenen Punkten für die Hochrechnung frisch geholt, ohne die Seite neu aufzubauen.
    @State private var neu: Pruefung.Uebersicht?
    /// Das Punktefeld der Hochrechnung, in dem getippt wird.
    @FocusState private var fokus: String?

    private var uebersicht: Pruefung.Uebersicht { neu ?? geladen }

    var body: some View {
        SakuSeite(titel: "Prüfung") {
            kopf
            if let leer = uebersicht.leer {
                SakuHinweis(leer)
            } else {
                bereiche
                PruefungHochrechnung(hochrechnung: uebersicht.hochrechnung, fokus: $fokus) { neu = $0 }
                verlauf
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) { if fokus != nil { PruefungFertig { fokus = nil } } }
        .onChange(of: geladen) { neu = nil }
    }

    /// Wie das Bildband der Web-Oberfläche: 頑張って · Viel Erfolg; läuft eine Simulation, führt der Knopf zurück ins Heft.
    private var kopf: some View {
        SakuKopf(bild: "shiken", kanji: "試", wort: "Prüfung", titel: "Prüfungssimulation") {
            if let laufend = uebersicht.laufend {
                Text(laufend.hinweis).font(.subheadline).opacity(0.85)
                NavigationLink(value: PruefungSeite.simulation(laufend.id)) {
                    Text("Weiter zur Simulation").frame(maxWidth: .infinity)
                }
                .buttonStyle(SakuKnopf(gefuellt: true))
                .frame(maxWidth: 420)
                .padding(.top, 12)
            } else {
                // das Japanische steht nie allein: die Übersetzung folgt im selben Satz
                Text("\(Text("頑張って").font(.mincho(15, relativeTo: .subheadline))) · \(uebersicht.motto)")
                    .font(.subheadline).opacity(0.85).accessibilityLabel(uebersicht.motto)
            }
        }
    }

    private var bereiche: some View {
        SakuAbschnitt("Neue Simulation", zusatz: uebersicht.laufend?.gesperrt, fuss: uebersicht.erklaerung) {
            SakuGruppe {
                ForEach(uebersicht.bereiche) { bereich in
                    NavigationLink(value: PruefungSeite.start(bereich, motto: uebersicht.motto)) {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(bereich.etikett).etikett()
                                Text(bereich.name).foregroundStyle(Color.sumi)
                                Text(bereich.eckdaten).kleinGedaempft()
                            }
                            .multilineTextAlignment(.leading)
                            Spacer(minLength: 8)
                            Image(systemName: uebersicht.laufend == nil ? "chevron.right" : "lock")
                                .font(.footnote.weight(.semibold)).foregroundStyle(Color.sumiMittel).accessibilityHidden(true)
                        }
                        .zeile()
                        .contentShape(Rectangle())
                        .accessibilityElement(children: .combine)
                    }
                    .buttonStyle(.zeile)
                    .disabled(uebersicht.laufend != nil)
                }
            }
            .opacity(uebersicht.laufend == nil ? 1 : 0.6)
        }
        .padding(.top, 8)
    }

    private var verlauf: some View {
        SakuAbschnitt("Verlauf") {
            if uebersicht.verlauf.isEmpty {
                Text(uebersicht.verlaufLeer).font(.subheadline).foregroundStyle(Color.sumiMittel)
            } else {
                SakuGruppe {
                    ForEach(uebersicht.verlauf) { lauf in
                        NavigationLink(value: PruefungSeite.simulation(lauf.id)) { zeile(lauf) }.buttonStyle(.zeile)
                    }
                }
            }
        }
        .padding(.top, 8)
    }

    private func zeile(_ lauf: Pruefung.Uebersicht.Lauf) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(lauf.bereich).foregroundStyle(Color.sumi)
                // „16.12.2026 · 74 Punkte · Note 3 · befriedigend“
                Text(([lauf.datum] + [lauf.punkte.map { "\($0) Punkte" }, lauf.note.map { "Note \($0)" }].compactMap { $0 }).joined(separator: " · "))
                    .kleinGedaempft()
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 8)
            // der Stempel nur mit dem deutschen Wort darunter
            VStack(spacing: 2) {
                if let bestanden = lauf.bestanden { SakuStempel(bestanden: bestanden, klein: true).accessibilityHidden(true) }
                Text(lauf.ergebnis).font(.caption).foregroundStyle(lauf.bestanden == nil ? Color.sumiMittel : Color.sumi)
            }
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Color.sumiMittel).accessibilityHidden(true)
        }
        .zeile()
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// Hochrechnung der Abschlussprüfung: je Prüfungsbereich die Punkte (eigene Angabe oder Schätzung), Gesamtpunkte, Note und
/// die Bestehensregeln. Eigene Punkte speichert die Einstellung des Servers, gerechnet wird dort.
struct PruefungHochrechnung: View {
    let hochrechnung: Pruefung.Uebersicht.Hochrechnung
    var fokus: FocusState<String?>.Binding
    /// Die Übersicht mit der neu gerechneten Hochrechnung.
    let geaendert: (Pruefung.Uebersicht) -> Void
    @Environment(Sitzung.self) private var sitzung
    /// Eingetippte eigene Punkte je Einstellung; fehlt der Eintrag, gilt der Stand des Servers.
    @State private var eingaben: [String: String] = [:]
    @State private var meldung: String?
    @ScaledMetric private var feldbreite: CGFloat = 72

    var body: some View {
        SakuAbschnitt("Hochrechnung deiner Abschlussprüfung", fuss: hochrechnung.erklaerung) {
            if let punkte = hochrechnung.punkte, let note = hochrechnung.note { gesamt(punkte, note) }
            SakuGruppe {
                ForEach(hochrechnung.zeilen) { zeile in self.zeile(zeile) }
            }
            if let meldung { SakuHinweis(meldung, art: .fehler) }
            VStack(alignment: .leading, spacing: 8) {
                ForEach(hochrechnung.regeln, id: \.text) { regel in
                    let (zeichen, wort, farbe) = Self.stand(regel.erfuellt)
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Image(systemName: zeichen).foregroundStyle(farbe).frame(width: 20)
                        Text(regel.text).foregroundStyle(regel.erfuellt == nil ? Color.sumiMittel : Color.sumi)
                    }
                    .font(.footnote)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(regel.text): \(wort)")
                }
            }
            .padding(.top, 4)
            ForEach(hochrechnung.ergaenzungen, id: \.self) { SakuHinweis($0) }
        }
        .padding(.top, 8)
        .onChange(of: fokus.wrappedValue) { alt, _ in if let alt { speichern(alt) } }
    }

    /// Zeichen, Wort und Farbe für erfüllt, nicht erfüllt und noch offen: nie nur die Farbe.
    private static func stand(_ erfuellt: Bool?) -> (String, String, Color) {
        switch erfuellt {
        case true?: ("checkmark", "erfüllt", .matcha)
        case false?: ("xmark", "nicht erfüllt", .beni)
        case nil: ("circle.dotted", "noch offen", .sumiMittel)
        }
    }

    private func gesamt(_ punkte: Int, _ note: String) -> some View {
        let (zeichen, _, farbe) = Self.stand(hochrechnung.bestanden)
        return HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text("\(punkte)").font(.zahlGross)
            VStack(alignment: .leading, spacing: 2) {
                Text(note).font(.subheadline).monospacedDigit()
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Image(systemName: zeichen).foregroundStyle(farbe).accessibilityHidden(true)
                    Text(hochrechnung.urteil)
                }
                .font(.subheadline.weight(.semibold))
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func zeile(_ zeile: Pruefung.Uebersicht.Hochrechnung.Zeile) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(zeile.name)
                Text("\(zeile.gewicht) · \(zeile.quelle) · Note \(zeile.note.map(String.init) ?? "–")").kleinGedaempft()
            }
            Spacer(minLength: 0)
            // leer: Saku schätzt, die Schätzung steht als Platzhalter da
            TextField(zeile.punkte.map(String.init) ?? "–", text: Binding(
                get: { eingaben[zeile.einstellung] ?? zeile.eigenePunkte.map(String.init) ?? "" },
                set: { eingaben[zeile.einstellung] = $0 }))
                .keyboardType(.numberPad)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .focused(fokus, equals: zeile.einstellung)
                .frame(width: feldbreite - 24)
                .pruefungFeld(fokus: fokus.wrappedValue == zeile.einstellung)
                .accessibilityLabel("Eigene Punkte für \(zeile.name)")
        }
        .zeile()
    }

    /// Das Feld wurde verlassen: geänderte Punkte speichern (leer löscht die eigene Angabe) und die Hochrechnung neu holen.
    private func speichern(_ einstellung: String) {
        guard let wert = eingaben[einstellung] else { return }
        Task {
            do {
                let _: Einstellungen = try await sitzung.sende("einstellungen/\(einstellung)", ["wert": wert.trimmingCharacters(in: .whitespaces)])
                let uebersicht: Pruefung.Uebersicht = try await sitzung.hole("shiken")
                meldung = nil
                // nur dieses Feld gilt wieder nach dem Server: in einem anderen wird vielleicht gerade getippt
                if eingaben[einstellung] == wert { eingaben[einstellung] = nil }
                geaendert(uebersicht)
            } catch {
                if !abgebrochen(error) { meldung = fehlertext(error) }
            }
        }
    }
}

extension View {
    /// Wie `eingabefeld`, aber in Papier statt Fläche: für Felder, die selbst in einer Fläche stehen (Zeile, Karte).
    func pruefungFeld(fokus: Bool) -> some View {
        padding(.horizontal, 12)
            .frame(minHeight: SakuMass.tippflaeche)
            .background(Color.washi, in: RoundedRectangle(cornerRadius: SakuMass.radius))
            .overlay(RoundedRectangle(cornerRadius: SakuMass.radius).strokeBorder(fokus ? Color.shu : Color.linie, lineWidth: fokus ? 2 : 1))
            .tint(Color.shu)  // Schreibmarke
    }
}

/// „Fertig“ über dem Ziffernblock, der keine Eingabetaste hat. Als Leiste der Seite statt als Tastaturleiste von SwiftUI:
/// die erschien über diesen Feldern nicht.
struct PruefungFertig: View {
    let aktion: () -> Void

    var body: some View {
        SakuLeiste {
            Button(action: aktion) { Text("Fertig").frame(maxWidth: .infinity) }.buttonStyle(SakuKnopf(gefuellt: true))
        }
    }
}
