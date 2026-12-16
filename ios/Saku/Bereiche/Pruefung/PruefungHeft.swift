import SwiftUI

/// Die laufende Simulation: oben die Uhr nach der Zeit des Servers, darunter das Deckblatt mit allen Aufgaben oder eine
/// Aufgabe mit ihren Teilaufgaben. Eingaben werden laufend zwischengespeichert; läuft die Uhr ab, wird abgegeben.
struct PruefungHeft: View {
    let lauf: PruefungLauf
    let heft: Pruefung.Heft
    /// nil: das Deckblatt mit der Liste der Aufgaben, sonst die Aufgabe an dieser Stelle.
    @State private var seite: Int?
    @State private var nachfrage = false
    @Environment(\.scenePhase) private var phase

    var body: some View {
        Group {
            if let seite, heft.aufgaben.indices.contains(seite) {
                aufgabe(heft.aufgaben[seite], nummer: seite)
            } else {
                deckblatt
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) { uhr }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Abgeben") { nachfrage = true }.disabled(lauf.laeuft)
            }
        }
        .alert("Wirklich abgeben?", isPresented: $nachfrage) {
            Button("Abgeben") { Task { await lauf.abgeben() } }
            Button("Weiter bearbeiten", role: .cancel) {}
        } message: {
            Text("\(beantwortet(heft.teile)) von \(heft.teile.count) Teilaufgaben sind beantwortet. Nach der Abgabe lässt sich nichts mehr ändern.")
        }
        // laufend zwischenspeichern: anderthalb Sekunden nach der letzten Änderung
        .task(id: lauf.werte) {
            try? await Task.sleep(for: .seconds(1.5))
            if !Task.isCancelled { await lauf.speichern() }
        }
        // Zeit um: Saku gibt selbst ab, auch wenn die App zwischendurch im Hintergrund war
        .task(id: lauf.ende) {
            try? await Task.sleep(for: .seconds(max(0, lauf.ende.timeIntervalSinceNow)))
            if !Task.isCancelled { await lauf.abgeben() }
        }
        // zurück in der App: die Uhr nach dem Server stellen; beim Verlassen sichern, was noch nicht dort ist
        .onChange(of: phase) { Task { await lauf.speichern(immer: phase == .active) } }
        .onDisappear { Task { await lauf.speichern() } }
    }

    // MARK: Uhr

    private var uhr: some View {
        let dauer = Double(heft.dauerMin * 60)
        return TimelineView(.periodic(from: .now, by: 1)) { takt in
            let rest = min(max(0, lauf.ende.timeIntervalSince(takt.date)), dauer)
            let sekunden = Int(rest.rounded(.up))
            let knapp = rest < 300  // die letzten fünf Minuten: andere Farbe und anderes Zeichen
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 12) {
                    ProgressView(value: rest, total: dauer).tint(knapp ? Color.beni : Color.sumi)
                    Label(String(format: "%d:%02d", sekunden / 60, sekunden % 60), systemImage: knapp ? "exclamationmark.circle" : "timer")
                        .font(.headline.monospacedDigit())
                        .foregroundStyle(knapp ? Color.beni : Color.sumi)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Restzeit")
                .accessibilityValue("\(sekunden / 60) Minuten, \(sekunden % 60) Sekunden")
                .accessibilityAddTraits(.updatesFrequently)
                if let fehler = lauf.fehler {
                    Label(fehler, systemImage: "exclamationmark.circle").font(.caption).foregroundStyle(Color.beni)
                } else if let gespeichert = lauf.gespeichert {
                    Text(gespeichert).font(.caption).monospacedDigit().foregroundStyle(Color.sumiMittel)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(maxWidth: 760, alignment: .leading)
            .frame(maxWidth: .infinity)
            .background(Color.washi)
            .overlay(alignment: .bottom) { Divider().overlay(Color.linie) }
        }
    }

    // MARK: Deckblatt

    private var deckblatt: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Abschlussprüfung · Simulation").etikett()
                    Text(lauf.stand.bereich).font(.titel).accessibilityAddTraits(.isHeader)
                    Text(heft.daten).font(.subheadline).monospacedDigit().foregroundStyle(Color.sumiMittel)
                }
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(heft.hinweise, id: \.self) { hinweis in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text("·").accessibilityHidden(true)
                            Text(hinweis)
                        }
                    }
                }
                .font(.subheadline)
                VStack(spacing: 0) {
                    ForEach(Array(heft.aufgaben.enumerated()), id: \.offset) { nummer, aufgabe in
                        Button { seite = nummer } label: { zeile(aufgabe) }.buttonStyle(.plain)
                        if nummer < heft.aufgaben.count - 1 { Divider().overlay(Color.linie) }
                    }
                }
                .padding(.horizontal, 16)
                .background(Color.washiHell, in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.linie, lineWidth: 1))
                Button { nachfrage = true } label: {
                    Group { if lauf.laeuft { ProgressView() } else { Text("Abgeben") } }.frame(maxWidth: .infinity)
                }
                .buttonStyle(SakuKnopf())
                .controlSize(.large)
                .disabled(lauf.laeuft)
            }
            .padding(16)
            .frame(maxWidth: 760, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
    }

    private func zeile(_ aufgabe: Pruefung.Heft.Aufgabe) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(aufgabe.titel).font(.body.weight(.medium)).foregroundStyle(Color.sumi)
                Text("\(aufgabe.zeit) · \(aufgabe.herkunft)").font(.footnote).monospacedDigit().foregroundStyle(Color.sumiMittel)
                Text("\(beantwortet(aufgabe.teilaufgaben)) von \(aufgabe.teilaufgaben.count) beantwortet")
                    .font(.footnote).monospacedDigit().foregroundStyle(Color.sumiMittel)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Color.sumiMittel).accessibilityHidden(true)
        }
        .padding(.vertical, 12)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }

    /// Wie viele der Teilaufgaben eine Eingabe haben (bei Code und SQL mehr als die Vorlage).
    private func beantwortet(_ teile: [Pruefung.Heft.Teil]) -> Int {
        teile.filter { teil in lauf.werte[teil.id].map { $0 != AntwortWert(fuer: teil.teilaufgabe.antwort) } ?? false }.count
    }

    // MARK: Aufgabe

    private func aufgabe(_ aufgabe: Pruefung.Heft.Aufgabe, nummer: Int) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(aufgabe.titel).font(.ueberschrift).accessibilityAddTraits(.isHeader)
                    Text("\(aufgabe.zeit) · \(aufgabe.herkunft)").font(.footnote).monospacedDigit().foregroundStyle(Color.sumiMittel)
                }
                // Ausgangssituation und Einleitung stehen einmal über allen Teilaufgaben
                if let kontext = aufgabe.kontextHtml { InhaltAnsicht(html: kontext) }
                ForEach(aufgabe.teilaufgaben) { teil in
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(teil.kennung).font(.headline).accessibilityAddTraits(.isHeader)
                            Spacer()
                            if let punkte = teil.teilaufgabe.punkteText {
                                Text(punkte).font(.footnote).monospacedDigit().foregroundStyle(Color.sumiMittel)
                            }
                        }
                        TeilaufgabeAnsicht(teilaufgabe: teil.teilaufgabe, mitKontext: false)
                        AntwortEingabe(antwort: teil.teilaufgabe.antwort, wert: Binding(
                            get: { lauf.werte[teil.id] ?? AntwortWert() }, set: { lauf.werte[teil.id] = $0 }))
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: 760, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .id(nummer)  // jede Aufgabe beginnt oben
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            // vor der ersten und nach der letzten Aufgabe liegt das Deckblatt: dort wird abgegeben
            PruefungBlaettern(titel: "Aufgabe \(nummer + 1) von \(heft.aufgaben.count)") {
                seite = nummer > 0 ? nummer - 1 : nil
            } weiter: {
                seite = nummer + 1 < heft.aufgaben.count ? nummer + 1 : nil
            } uebersicht: {
                seite = nil
            }
        }
    }
}

/// Leiste unter einer Seite von Heft oder Auswertung: zurück, zur Übersicht aller Seiten, weiter.
struct PruefungBlaettern: View {
    /// „Aufgabe 2 von 5“
    let titel: String
    let zurueck: () -> Void
    let weiter: () -> Void
    let uebersicht: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Button(action: zurueck) { Image(systemName: "chevron.left") }.accessibilityLabel("Zurück")
            Button(action: uebersicht) { Label(titel, systemImage: "list.bullet").monospacedDigit().frame(maxWidth: .infinity) }
                .accessibilityHint("Zeigt die Übersicht.")
            Button(action: weiter) { Image(systemName: "chevron.right") }.accessibilityLabel("Weiter")
        }
        .buttonStyle(SakuKnopf())
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .frame(maxWidth: 760)
        .frame(maxWidth: .infinity)
        .background(Color.washi)
        .overlay(alignment: .top) { Divider().overlay(Color.linie) }
    }
}
