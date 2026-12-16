import SwiftUI

/// Übersicht des Bereichs Prüfung: laufende Simulation, Bereiche zum Starten, Hochrechnung der Abschlussprüfung, Verlauf.
struct PruefungUebersicht: View {
    let geladen: Pruefung.Uebersicht
    /// Nach eigenen Punkten für die Hochrechnung frisch geholt, ohne die Seite neu aufzubauen.
    @State private var neu: Pruefung.Uebersicht?

    private var uebersicht: Pruefung.Uebersicht { neu ?? geladen }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("試").font(.ueberschrift).accessibilityHidden(true)
                    Text("Prüfungssimulation").etikett()
                }
                if let leer = uebersicht.leer {
                    Text(leer).foregroundStyle(Color.sumiMittel)
                } else {
                    if let laufend = uebersicht.laufend { weiter(laufend) }
                    bereiche
                    PruefungHochrechnung(hochrechnung: uebersicht.hochrechnung) { neu = $0 }
                    verlauf
                }
            }
            .padding(16)
            .frame(maxWidth: 760, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .onChange(of: geladen) { neu = nil }
    }

    private func weiter(_ laufend: Pruefung.Uebersicht.Laufend) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(laufend.hinweis, systemImage: "timer")
            NavigationLink(value: PruefungSeite.simulation(laufend.id)) {
                Text("Weiter zur Simulation").frame(maxWidth: .infinity)
            }
            .buttonStyle(SakuKnopf(gefuellt: true))
        }
        .karte()
    }

    private var bereiche: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Neue Simulation").font(.ueberschrift).accessibilityAddTraits(.isHeader)
            Text(uebersicht.erklaerung).font(.subheadline).foregroundStyle(Color.sumiMittel)
            if let laufend = uebersicht.laufend {
                Label(laufend.gesperrt, systemImage: "lock").font(.footnote).foregroundStyle(Color.sumiMittel)
            }
            ForEach(uebersicht.bereiche) { bereich in
                NavigationLink(value: PruefungSeite.start(bereich, motto: uebersicht.motto)) {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(bereich.etikett).etikett()
                            Text(bereich.name).font(.body.weight(.medium)).foregroundStyle(Color.sumi).multilineTextAlignment(.leading)
                            Text(bereich.eckdaten).font(.footnote).monospacedDigit().foregroundStyle(Color.sumiMittel).multilineTextAlignment(.leading)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Color.sumiMittel).accessibilityHidden(true)
                    }
                    .frame(minHeight: 44)
                    .karte()
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(uebersicht.laufend != nil)
                .opacity(uebersicht.laufend == nil ? 1 : 0.5)
            }
        }
    }

    private var verlauf: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Verlauf").font(.ueberschrift).accessibilityAddTraits(.isHeader)
            if uebersicht.verlauf.isEmpty {
                Text(uebersicht.verlaufLeer).font(.subheadline).foregroundStyle(Color.sumiMittel)
            } else {
                VStack(spacing: 0) {
                    ForEach(uebersicht.verlauf) { lauf in
                        NavigationLink(value: PruefungSeite.simulation(lauf.id)) { zeile(lauf) }.buttonStyle(.plain)
                        if lauf.id != uebersicht.verlauf.last?.id { Divider().overlay(Color.linie) }
                    }
                }
                .padding(.horizontal, 16)
                .background(Color.washiHell, in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.linie, lineWidth: 1))
            }
        }
    }

    private func zeile(_ lauf: Pruefung.Uebersicht.Lauf) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(lauf.bereich).font(.body.weight(.medium)).foregroundStyle(Color.sumi).multilineTextAlignment(.leading)
                // „16.12.2026 · 74 Punkte · Note 3 · befriedigend“
                Text(([lauf.datum] + [lauf.punkte.map { "\($0) Punkte" }, lauf.note.map { "Note \($0)" }].compactMap { $0 }).joined(separator: " · "))
                    .font(.footnote).monospacedDigit().foregroundStyle(Color.sumiMittel).multilineTextAlignment(.leading)
            }
            Spacer(minLength: 0)
            HStack(spacing: 6) {
                // Stempelzeichen nur mit dem deutschen Wort daneben
                if let bestanden = lauf.bestanden {
                    Text(bestanden ? "合格" : "再").font(.system(.subheadline, design: .serif).weight(.bold))
                        .foregroundStyle(bestanden ? Color.shu : Color.sumiMittel).accessibilityHidden(true)
                }
                Text(lauf.ergebnis).font(.subheadline).foregroundStyle(lauf.stand == "offen" ? Color.sumiMittel : Color.sumi)
            }
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Color.sumiMittel).accessibilityHidden(true)
        }
        .padding(.vertical, 12)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
}

/// Hochrechnung der Abschlussprüfung: je Prüfungsbereich die Punkte (eigene Angabe oder Schätzung), Gesamtpunkte, Note und
/// die Bestehensregeln. Eigene Punkte speichert die Einstellung des Servers, gerechnet wird dort.
struct PruefungHochrechnung: View {
    let hochrechnung: Pruefung.Uebersicht.Hochrechnung
    /// Die Übersicht mit der neu gerechneten Hochrechnung.
    let geaendert: (Pruefung.Uebersicht) -> Void
    @Environment(Sitzung.self) private var sitzung
    /// Eingetippte eigene Punkte je Einstellung; fehlt der Eintrag, gilt der Stand des Servers.
    @State private var eingaben: [String: String] = [:]
    @State private var meldung: String?
    @FocusState private var fokus: String?
    @ScaledMetric private var feldbreite: CGFloat = 72

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Hochrechnung deiner Abschlussprüfung").font(.ueberschrift).accessibilityAddTraits(.isHeader)
            Text(hochrechnung.erklaerung).font(.subheadline).foregroundStyle(Color.sumiMittel)
            if let punkte = hochrechnung.punkte, let note = hochrechnung.note { gesamt(punkte, note) }
            VStack(spacing: 0) {
                ForEach(hochrechnung.zeilen) { zeile in
                    self.zeile(zeile)
                    if zeile.id != hochrechnung.zeilen.last?.id { Divider().overlay(Color.linie) }
                }
            }
            .padding(.horizontal, 16)
            .background(Color.washiHell, in: RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.linie, lineWidth: 1))
            if let meldung {
                Label(meldung, systemImage: "exclamationmark.circle").font(.subheadline).foregroundStyle(Color.beni)
            }
            VStack(alignment: .leading, spacing: 6) {
                ForEach(hochrechnung.regeln, id: \.text) { regel in
                    let (zeichen, wort, farbe) = Self.stand(regel.erfuellt)
                    Label { Text(regel.text) } icon: { Image(systemName: zeichen).foregroundStyle(farbe) }
                        .font(.footnote)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(regel.text): \(wort)")
                }
            }
            ForEach(hochrechnung.ergaenzungen, id: \.self) { Text($0).font(.footnote).karte() }
        }
        .onChange(of: fokus) { alt, _ in if let alt { speichern(alt) } }
        .toolbar {
            // nur, solange hier getippt wird: sonst stünde der Knopf auch über fremden Feldern
            ToolbarItemGroup(placement: .keyboard) {
                if fokus != nil {
                    Spacer()
                    Button("Fertig") { fokus = nil }
                }
            }
        }
    }

    /// Zeichen, Wort und Farbe für erfüllt, nicht erfüllt und noch offen: nie nur die Farbe.
    private static func stand(_ erfuellt: Bool?) -> (String, String, Color) {
        switch erfuellt {
        case true?: ("checkmark.circle", "erfüllt", .matcha)
        case false?: ("xmark.circle", "nicht erfüllt", .beni)
        case nil: ("circle.dotted", "noch offen", .sumiMittel)
        }
    }

    private func gesamt(_ punkte: Int, _ note: String) -> some View {
        let (zeichen, _, farbe) = Self.stand(hochrechnung.bestanden)
        return HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(punkte)").font(.zahlGross)
            VStack(alignment: .leading, spacing: 2) {
                Text(note).font(.subheadline).monospacedDigit()
                Label(hochrechnung.urteil, systemImage: zeichen).font(.subheadline.weight(.semibold)).foregroundStyle(farbe)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func zeile(_ zeile: Pruefung.Uebersicht.Hochrechnung.Zeile) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(zeile.name).font(.subheadline.weight(.medium))
                Text("\(zeile.gewicht) · \(zeile.quelle) · Note \(zeile.note.map(String.init) ?? "–")")
                    .font(.caption).monospacedDigit().foregroundStyle(Color.sumiMittel)
            }
            Spacer(minLength: 0)
            // leer: Saku schätzt, die Schätzung steht als Platzhalter da
            TextField(zeile.punkte.map(String.init) ?? "–", text: Binding(
                get: { eingaben[zeile.einstellung] ?? zeile.eigenePunkte.map(String.init) ?? "" },
                set: { eingaben[zeile.einstellung] = $0 }))
                .keyboardType(.numberPad)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .focused($fokus, equals: zeile.einstellung)
                .padding(.horizontal, 10)
                .frame(width: feldbreite)
                .frame(minHeight: 44)
                .background(Color.washi, in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.linie, lineWidth: 1))
                .accessibilityLabel("Eigene Punkte für \(zeile.name)")
        }
        .padding(.vertical, 10)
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
