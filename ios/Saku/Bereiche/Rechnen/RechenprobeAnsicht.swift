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
        .background(Color.washi)
        .navigationTitle("Probeprüfung")
        .navigationBarTitleDisplayMode(.inline)
        .rechenZurueckNachfrage(aktiv: offen, titel: "Probeprüfung verlassen?",
                                text: "Die Zeit läuft weiter. Über „Weiter zur Probeprüfung“ kommst du zurück zu deinen Antworten.",
                                knopf: "Verlassen", verwirft: false, davor: sichern)
        .task { if let id, probe == nil { holen { try await sitzung.hole("rechnen/probe/\(id)") } } }
    }

    // MARK: Startseite

    private func start(_ start: Rechnen.Probestart) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(start.ueberschrift).font(.ueberschrift)
                Text("Saku stellt aus den Rechenaufgaben deiner Prüfung (\(start.umfang)) eine Prüfung zusammen, die es so nie gab: Jede Gruppe kommt vor, was zuletzt oft falsch war, etwas häufiger. Die Punkte richten sich nach dem Aufwand. SQL und Pseudocode darfst du ausführen.")
                Text("Nach der Abgabe stehen Punkte je Aufgabe, Note nach dem IHK-Schlüssel und jeder Lösungsweg da. Jede Aufgabe zählt auch im Rechentrainer, für fällige Arten und das Tagesziel.")
                if start.laufend != nil {
                    Label("Eine Probeprüfung läuft noch.", systemImage: "timer").font(.subheadline.weight(.semibold))
                }
                RechenFehlerzeile(meldung: meldung)
                RechenKnopf(titel: start.knopf, laeuft: laeuft) { holen { try await sitzung.sende("rechnen/probe/neu") } }
                verlauf(start.verlauf).padding(.top, 12)
            }
            .padding(16)
            .frame(maxWidth: 760, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
    }

    private func verlauf(_ eintraege: [Rechnen.Probestart.Eintrag]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Verlauf").etikett().accessibilityAddTraits(.isHeader)
            if eintraege.isEmpty {
                Text("Noch keine Probeprüfung. Sie ist unbegrenzt wiederholbar, jede ist neu.")
                    .font(.subheadline).foregroundStyle(Color.sumiMittel)
            } else {
                VStack(spacing: 0) {
                    ForEach(eintraege) { eintrag in
                        Button { holen { try await sitzung.hole("rechnen/probe/\(eintrag.id)") } } label: { zeile(eintrag) }
                            .buttonStyle(.plain)
                            .disabled(laeuft)
                        if eintrag.id != eintraege.last?.id { Divider().overlay(Color.linie) }
                    }
                }
                .padding(.horizontal, 16)
                .background(Color.washiHell, in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.linie, lineWidth: 1))
            }
        }
    }

    private func zeile(_ eintrag: Rechnen.Probestart.Eintrag) -> some View {
        // Zeichen und Wort, die Farbe kommt nur dazu: bestanden, noch nicht, nicht abgegeben
        let (zeichen, farbe): (String, Color) = switch eintrag.bestanden {
        case true?: ("checkmark.seal", .matcha)
        case false?: ("xmark.seal", .beni)
        case nil: ("clock", .sumiMittel)
        }
        return HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("\(eintrag.datum) · \(eintrag.umfang)").font(.body.weight(.medium)).monospacedDigit().foregroundStyle(Color.sumi)
                if let punkte = eintrag.punkteText, let note = eintrag.noteText {
                    Text("\(punkte) Punkte · Note \(note)").font(.footnote).monospacedDigit().foregroundStyle(Color.sumiMittel)
                }
                Label {
                    Text(eintrag.ergebnis).foregroundStyle(Color.sumi)
                } icon: {
                    Image(systemName: zeichen).foregroundStyle(farbe)
                }
                .font(.footnote)
                .multilineTextAlignment(.leading)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Color.sumiMittel).accessibilityHidden(true)
        }
        .padding(.vertical, 12)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }

    // MARK: Heft

    private func heft(_ probe: Rechnen.Probe) -> some View {
        let eintraege = probe.aufgaben.map { RechenheftEintrag(kopf: $0.titel, herkunft: $0.herkunft, zeile: $0.zeit, aufgabe: $0.aufgabe) }
        return RechenheftAnsicht(eintraege: eintraege, ende: ende, minuten: probe.minuten, eingaben: $eingaben, ergebnis: probe.ergebnis,
                                 laeuft: laeuft, abgabeFehler: $abgabeFehler, stand: gespeichert, nachfrage: "Probeprüfung abgeben?",
                                 weg: "Lösungsweg", aehnliches: true, abgeben: abgeben) {
            deckblatt(probe)
        } danach: {
            RechenFehlerzeile(meldung: meldung)
            RechenKnopf(titel: "Neue Probeprüfung", laeuft: laeuft) { holen { try await sitzung.sende("rechnen/probe/neu") } }
            Button {
                self.probe = nil
                stand += 1
            } label: {
                Text("Verlauf").frame(maxWidth: .infinity)
            }
            .buttonStyle(SakuKnopf())
            .controlSize(.large)
            .disabled(laeuft)
        }
        // wie im Web: kurz nach der letzten Eingabe speichern
        .task(id: eingaben) {
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { await sichern() }
        }
    }

    private func deckblatt(_ probe: Rechnen.Probe) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Probeprüfung aus Generatoren").etikett()
            Text(probe.umfang).font(.ueberschrift).accessibilityAddTraits(.isHeader)
            Text(probe.daten).font(.subheadline).monospacedDigit()
            VStack(alignment: .leading, spacing: 4) {
                Text(probe.zeitplan)
                Text("Zahlen mit Komma oder Punkt, die Einheit darf dahinter stehen.")
                Text("SQL und Pseudocode darfst du ausführen. Gewertet wird, ob das Ergebnis wie bei der Musterlösung ist.")
                Text("Deine Antworten werden laufend gespeichert. Saku wertet bei der Abgabe alles selbst aus.")
            }
            .font(.footnote)
            .foregroundStyle(Color.sumiMittel)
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
        rechnenTastaturSchliessen()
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
