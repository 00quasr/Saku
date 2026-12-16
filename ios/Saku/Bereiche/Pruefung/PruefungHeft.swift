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
        // die letzten fünf Minuten sind knapp
        .safeAreaInset(edge: .top, spacing: SakuMass.rand) {
            SakuUhr(ende: lauf.ende, dauer: Double(heft.dauerMin * 60), knappAb: 300, stand: lauf.gespeichert, fehler: lauf.fehler)
        }
        .toolbar {
            // von jeder Seite aus erreichbar, nicht nur vom Deckblatt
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

    // MARK: Deckblatt

    private var deckblatt: some View {
        SakuSeite(titel: lauf.stand.bereich) {
            SakuKopf(bild: "shiken", kanji: "試", wort: "Simulation", titel: lauf.stand.bereich, schmal: true)
            SakuAbschnitt("Abschlussprüfung · Simulation") {
                Text(heft.daten).font(.subheadline).monospacedDigit()
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(heft.hinweise, id: \.self) { Text($0).kleinGedaempft() }
                }
            }
            .karte()
            SakuAbschnitt("Aufgaben", zusatz: "\(beantwortet(heft.teile)) von \(heft.teile.count) beantwortet") {
                SakuGruppe {
                    ForEach(Array(heft.aufgaben.enumerated()), id: \.offset) { nummer, aufgabe in
                        Button { seite = nummer } label: { zeile(aufgabe) }.buttonStyle(.zeile)
                    }
                }
            }
            .padding(.top, 8)
            Button { nachfrage = true } label: {
                Group { if lauf.laeuft { ProgressView().tint(Color.sumiMittel) } else { Text("Abgeben") } }.frame(maxWidth: .infinity)
            }
            .buttonStyle(SakuKnopf(gefuellt: true))
            .disabled(lauf.laeuft)
        }
    }

    private func zeile(_ aufgabe: Pruefung.Heft.Aufgabe) -> some View {
        let fertig = beantwortet(aufgabe.teilaufgaben), alle = aufgabe.teilaufgaben.count
        return SakuZeile(aufgabe.titel, text: "\(aufgabe.zeit) · \(aufgabe.herkunft) · \(fertig) von \(alle) beantwortet") {
            // leer, angefangen, alles beantwortet: die Zahl steht als Text daneben
            Circle().trim(from: 0, to: alle > 0 ? CGFloat(fertig) / CGFloat(alle) : 0).rotation(.degrees(-90)).fill(Color.sumi)
                .overlay(Circle().strokeBorder(fertig > 0 ? Color.sumi : Color.sumiMittel, lineWidth: 1.5))
                .frame(width: 10, height: 10).frame(width: 20).accessibilityHidden(true)
        }
    }

    /// Wie viele der Teilaufgaben eine Eingabe haben (bei Code und SQL mehr als die Vorlage).
    private func beantwortet(_ teile: [Pruefung.Heft.Teil]) -> Int {
        teile.filter { teil in lauf.werte[teil.id].map { $0 != AntwortWert(fuer: teil.teilaufgabe.antwort) } ?? false }.count
    }

    // MARK: Aufgabe

    private func aufgabe(_ aufgabe: Pruefung.Heft.Aufgabe, nummer: Int) -> some View {
        SakuSeite(titel: lauf.stand.bereich) {
            VStack(alignment: .leading, spacing: 4) {
                // schon großgeschrieben: `etikett()` misst sonst den kleinen Text und kürzt, wenn die Versalien eine Zeile mehr brauchen
                Text(lauf.stand.bereich.uppercased()).etikett().accessibilityLabel(lauf.stand.bereich)
                Text(aufgabe.titel).font(.ueberschrift).accessibilityAddTraits(.isHeader)
                Text("\(aufgabe.zeit) · \(aufgabe.herkunft)").kleinGedaempft()
            }
            // Ausgangssituation und Einleitung stehen einmal über allen Teilaufgaben
            if let kontext = aufgabe.kontextHtml { InhaltAnsicht(html: kontext) }
            ForEach(aufgabe.teilaufgaben) { teil in
                Color.linie.frame(height: 1)
                HStack(alignment: .firstTextBaseline) {
                    Text(teil.kennung).font(.ueberschrift).accessibilityAddTraits(.isHeader)
                    Spacer()
                    if let punkte = teil.teilaufgabe.punkteText { Text(punkte).kleinGedaempft() }
                }
                TeilaufgabeAnsicht(teilaufgabe: teil.teilaufgabe, mitKontext: false)
                AntwortEingabe(antwort: teil.teilaufgabe.antwort, wert: Binding(
                    get: { lauf.werte[teil.id] ?? AntwortWert() }, set: { lauf.werte[teil.id] = $0 }))
            }
        }
        .id(nummer)  // jede Aufgabe beginnt oben
        .scrollDismissesKeyboard(.interactively)
        .zurueckZurUebersicht { seite = nil }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            // vor der ersten und nach der letzten Aufgabe liegt das Deckblatt: dort wird abgegeben
            SakuBlaettern(titel: "Aufgabe \(nummer + 1) von \(heft.aufgaben.count)") {
                seite = nummer > 0 ? nummer - 1 : nil
            } weiter: {
                seite = nummer + 1 < heft.aufgaben.count ? nummer + 1 : nil
            } uebersicht: {
                seite = nil
            }
        }
    }
}
