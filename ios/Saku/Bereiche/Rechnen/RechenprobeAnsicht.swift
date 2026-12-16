import SwiftUI

/// Probeprüfung aus den Generatoren: Startseite mit Verlauf, das Heft gegen die Uhr, nach der Abgabe Punkte, Note und
/// Lösungswege. Die Prüfung liegt auf dem Server: Antworten werden laufend gespeichert, die Uhr läuft dort weiter, und
/// wer die App verlässt, kommt über die Startseite zurück ins Heft.
struct RechenprobeAnsicht: View {
    /// Aus einem Verweis (`/rechnen/probe/12`): gleich dieses Heft.
    var id: Int?
    @Environment(Sitzung.self) private var sitzung
    /// Das offene Heft, laufend oder ausgewertet; ohne es die Startseite.
    @State private var probe: Rechnen.Probe?
    @State private var ende = Date.distantFuture
    /// Je Aufgabe die Eingaben nach Feldname.
    @State private var eingaben: [[String: String]] = []
    /// Was der Server davon schon hat.
    @State private var gesichert: [[String: String]] = []
    /// Satz des Servers nach dem Speichern, neben der Uhr.
    @State private var gespeichert: String?
    @State private var meldung: String?
    @State private var abgabeFehler: String?
    @State private var laeuft = false
    /// Zählt hoch, wenn man aus einem Heft zur Startseite kommt: der Verlauf hat sich geändert.
    @State private var stand = 0

    private var offen: Bool { probe != nil && probe?.ergebnis == nil }

    var body: some View {
        Group {
            if let probe {
                heft(probe)
            } else {
                Laden(kennung: stand) {
                    try await sitzung.hole("rechnen/probe") as Rechnen.Probestart
                } inhalt: { start in
                    self.start(start)
                }
            }
        }
        .navigationTitle("Probeprüfung")
        .navigationBarTitleDisplayMode(.inline)
        .task { if let id, probe == nil { holen { try await sitzung.hole("rechnen/probe/\(id)") } } }
    }

    // MARK: Startseite

    private func start(_ start: Rechnen.Probestart) -> some View {
        SakuSeite(titel: "Probeprüfung") {
            SakuKopf(bild: "keiko", kanji: "算", wort: "Rechnen", titel: "Probeprüfung", schmal: true)
            Text(start.ueberschrift).font(.ueberschrift).monospacedDigit().padding(.top, 8)
            Text("Saku stellt aus den Rechenaufgaben deiner Prüfung (\(start.umfang)) eine Prüfung zusammen, die es so nie gab: Jede Gruppe kommt vor, was zuletzt oft falsch war, etwas häufiger. Die Punkte richten sich nach dem Aufwand. SQL und Pseudocode darfst du ausführen.")
            Text("Nach der Abgabe stehen Punkte je Aufgabe, Note nach dem IHK-Schlüssel und jeder Lösungsweg da. Jede Aufgabe zählt auch im Rechentrainer, für fällige Arten und das Tagesziel.")
                .font(.subheadline).foregroundStyle(Color.sumiMittel)
            if start.laufend != nil { SakuHinweis("Eine Probeprüfung läuft noch.") }
            if let meldung { SakuHinweis(meldung, art: .fehler) }
            RechenKnopf(titel: start.knopf, laeuft: laeuft) { holen { try await sitzung.sende("rechnen/probe/neu") } }
            SakuAbschnitt("Verlauf") {
                if start.verlauf.isEmpty {
                    Text("Noch keine Probeprüfung. Sie ist unbegrenzt wiederholbar, jede ist neu.").font(.subheadline).foregroundStyle(Color.sumiMittel)
                } else {
                    SakuGruppe {
                        ForEach(start.verlauf) { eintrag in
                            Button { holen { try await sitzung.hole("rechnen/probe/\(eintrag.id)") } } label: { zeile(eintrag) }
                                .buttonStyle(.zeile)
                                .disabled(laeuft)
                        }
                    }
                }
            }
            .padding(.top, 16)
        }
    }

    private func zeile(_ eintrag: Rechnen.Probestart.Eintrag) -> some View {
        let zahlen = [eintrag.datum, eintrag.punkteText.map { "\($0) Punkte" }, eintrag.noteText.map { "Note \($0)" }].compactMap { $0 }
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(eintrag.umfang).foregroundStyle(Color.sumi)
                Text(zahlen.joined(separator: " · ")).kleinGedaempft()
                // läuft oder nicht abgegeben: der Satz des Servers statt eines Stempels
                if eintrag.bestanden == nil { Text(eintrag.ergebnis).kleinGedaempft() }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 8)
            // der Stempel nur mit dem deutschen Wort darunter
            if let bestanden = eintrag.bestanden {
                VStack(spacing: 2) {
                    SakuStempel(bestanden: bestanden, klein: true).accessibilityHidden(true)
                    Text(eintrag.ergebnis).font(.caption).foregroundStyle(Color.sumi)
                }
            }
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Color.sumiMittel).accessibilityHidden(true)
        }
        .zeile()
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    // MARK: Heft

    private func heft(_ probe: Rechnen.Probe) -> some View {
        let eintraege = probe.aufgaben.map { RechenheftEintrag(kopf: $0.titel, zeile: "\($0.punkteText) · \($0.zeit)", aufgabe: $0.aufgabe) }
        return RechenheftAnsicht(titel: "Probeprüfung", eintraege: eintraege, ende: ende, minuten: probe.minuten, eingaben: $eingaben,
                                 ergebnis: probe.ergebnis, laeuft: laeuft, abgabeFehler: $abgabeFehler, stand: gespeichert,
                                 nachfrage: "Probeprüfung abgeben?", weg: "Lösungsweg", aehnliches: true,
                                 zurueck: RechenheftNachfrage(titel: "Probeprüfung verlassen?",
                                                              text: "Die Zeit läuft weiter. Über „Weiter zur Probeprüfung“ kommst du zurück zu deinen Antworten.",
                                                              knopf: "Verlassen", verwirft: false, davor: sichern),
                                 abgeben: abgeben) {
            deckblatt(probe)
        } danach: {
            if let meldung { SakuHinweis(meldung, art: .fehler) }
            RechenKnopf(titel: "Neue Probeprüfung", laeuft: laeuft) { holen { try await sitzung.sende("rechnen/probe/neu") } }
            Button {
                self.probe = nil
                stand += 1
            } label: {
                Text("Verlauf").frame(maxWidth: .infinity)
            }
            .buttonStyle(SakuKnopf())
            .disabled(laeuft)
        }
        // wie im Web: kurz nach der letzten Eingabe speichern
        .task(id: eingaben) {
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { await sichern() }
        }
    }

    /// Deckblatt wie im Aufgabenheft der IHK: Umfang, Eckdaten und die Hinweise zur Bearbeitung.
    private func deckblatt(_ probe: Rechnen.Probe) -> some View {
        SakuAbschnitt("Probeprüfung aus Generatoren") {
            Text(probe.umfang).font(.ueberschrift).accessibilityAddTraits(.isHeader)
            Text(probe.daten).font(.subheadline).monospacedDigit()
            VStack(alignment: .leading, spacing: 4) {
                ForEach([probe.zeitplan, "Zahlen mit Komma oder Punkt, die Einheit darf dahinter stehen.",
                         "SQL und Pseudocode darfst du ausführen. Gewertet wird, ob das Ergebnis wie bei der Musterlösung ist.",
                         "Deine Antworten werden laufend gespeichert. Saku wertet bei der Abgabe alles selbst aus."], id: \.self) { satz in
                    Text(satz).kleinGedaempft()
                }
            }
        }
        .karte()
    }

    // MARK: Aufrufe

    /// Ein Heft holen (neu, die laufende oder eins aus dem Verlauf) und zeigen; die Uhr läuft ab der Restzeit des Servers.
    private func holen(_ aufruf: @escaping () async throws -> Rechnen.Probe) {
        guard !laeuft else { return }
        laeuft = true
        Task {
            defer { laeuft = false }
            do {
                let neu = try await aufruf()
                (eingaben, gesichert, gespeichert, meldung, abgabeFehler) = (neu.eingaben, neu.eingaben, nil, nil, nil)
                ende = Date().addingTimeInterval(Double(neu.rest))
                probe = neu
            } catch {
                if !abgebrochen(error) { meldung = fehlertext(error) }
            }
        }
    }

    /// Zwischenspeichern, wenn sich seit dem letzten Mal etwas geändert hat.
    private func sichern() async {
        guard let probe, probe.ergebnis == nil, eingaben != gesichert else { return }
        let jetzt = eingaben
        do {
            let antwort: Rechnen.Gespeichert = try await sitzung.sende("rechnen/probe/\(probe.id)/speichern", probe.abgabe(jetzt))
            (gesichert, gespeichert) = (jetzt, antwort.text)
        } catch {
            if !abgebrochen(error) { gespeichert = "Nicht gespeichert: \(fehlertext(error))" }
        }
    }

    private func abgeben() {
        guard let probe, probe.ergebnis == nil, !laeuft else { return }
        sakuTastaturSchliessen()
        laeuft = true
        Task {
            defer { laeuft = false }
            do {
                let neu: Rechnen.Probe = try await sitzung.sende("rechnen/probe/\(probe.id)/abgeben", probe.abgabe(eingaben))
                abgabeFehler = nil
                self.probe = neu
                if let ergebnis = neu.ergebnis { AccessibilityNotification.Announcement("\(ergebnis.punkteText). \(ergebnis.noteText)").post() }
            } catch {
                if !abgebrochen(error) { abgabeFehler = fehlertext(error) }
            }
        }
    }
}
