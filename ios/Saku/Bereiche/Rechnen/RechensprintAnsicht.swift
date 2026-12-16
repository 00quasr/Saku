import SwiftUI

/// Rechen-Sprint: ein paar Aufgaben gegen die Uhr; bei der Abgabe (oder wenn die Zeit um ist) Punkte, Note und Rechenwege.
struct RechensprintAnsicht: View {
    @Environment(Sitzung.self) private var sitzung
    @State private var sprint: Rechnen.Sprint?
    /// Die Uhr läuft auf dem Gerät, ab dem Moment, in dem die Aufgaben da sind; die Dauer misst der Server.
    @State private var ende = Date.distantFuture
    /// Je Aufgabe die Eingaben nach Feldname.
    @State private var eingaben: [[String: String]] = []
    @State private var ergebnis: Rechnen.Sprintergebnis?
    @State private var meldung: String?
    @State private var laeuft = false
    @FocusState private var fokus: String?

    var body: some View {
        Group {
            if let sprint {
                lauf(sprint)
            } else {
                Laden {
                    try await sitzung.hole("rechnen/sprint") as Rechnen.SprintEckdaten
                } inhalt: { eckdaten in
                    start(eckdaten)
                }
            }
        }
        .background(Color.washi)
        .navigationTitle("Rechen-Sprint")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: Startseite

    private func start(_ eckdaten: Rechnen.SprintEckdaten) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("\(eckdaten.anzahl) Aufgaben, \(eckdaten.minuten) Minuten.").font(.ueberschrift)
                Text("Gemischt aus den Arten deiner Prüfung, je nach Lernpfad. SQL und eigener Pseudocode sind nicht dabei, die brauchen Ausführen und mehr Zeit. Was zuletzt oft falsch war, kommt häufiger.")
                Text("Jede Aufgabe bringt \(eckdaten.punkte) Punkte, anteilig nach richtig gelösten Feldern, zusammen \(eckdaten.anzahl * eckdaten.punkte) wie in der Prüfung. Am Ende stehen Punkte, Note nach dem IHK-Schlüssel und zu jeder Aufgabe der Rechenweg. Läuft die Zeit ab, gibt Saku selbst ab.")
                fehlerzeile
                knopf("Sprint starten", aktion: starten)
            }
            .padding(16)
            .frame(maxWidth: 760, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: Lauf und Auswertung

    private func lauf(_ sprint: Rechnen.Sprint) -> some View {
        ScrollViewReader { leser in
            ScrollView {
                VStack(alignment: .leading, spacing: 32) {
                    if let ergebnis { auswertung(ergebnis).id("ergebnis") }
                    ForEach(Array(sprint.aufgaben.enumerated()), id: \.offset) { nummer, aufgabe in
                        karte(aufgabe, nummer: nummer, sprint: sprint)
                    }
                    if ergebnis == nil {
                        VStack(alignment: .leading, spacing: 12) {
                            fehlerzeile
                            knopf("Abgeben und auswerten", aktion: abgeben)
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
        .safeAreaInset(edge: .top, spacing: 0) { if ergebnis == nil { uhr(sprint) } }
        .task(id: sprint.start) {
            // Zeit um: Saku gibt selbst ab, auch wenn die App zwischendurch im Hintergrund war
            try? await Task.sleep(for: .seconds(max(0, ende.timeIntervalSinceNow)))
            if !Task.isCancelled { abgeben() }
        }
    }

    private func uhr(_ sprint: Rechnen.Sprint) -> some View {
        let dauer = Double(sprint.minuten * 60)
        return TimelineView(.periodic(from: .now, by: 1)) { takt in
            let rest = min(max(0, ende.timeIntervalSince(takt.date)), dauer)
            let sekunden = Int(rest.rounded(.up))
            let knapp = rest < 60  // die letzte Minute: andere Farbe und anderes Zeichen
            HStack(spacing: 12) {
                ProgressView(value: rest, total: dauer).tint(knapp ? Color.beni : Color.sumi)
                Label(String(format: "%d:%02d", sekunden / 60, sekunden % 60), systemImage: knapp ? "exclamationmark.circle" : "timer")
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(knapp ? Color.beni : Color.sumi)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
            .background(Color.washi)
            .overlay(alignment: .bottom) { Divider().overlay(Color.linie) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Verbleibende Zeit")
            .accessibilityValue("\(sekunden / 60) Minuten, \(sekunden % 60) Sekunden")
            .accessibilityAddTraits(.updatesFrequently)
        }
    }

    private func karte(_ aufgabe: Rechnen.Aufgabe, nummer: Int, sprint: Rechnen.Sprint) -> some View {
        let teil = ergebnis.flatMap { $0.aufgaben.indices.contains(nummer) ? $0.aufgaben[nummer] : nil }
        // die Abgabe ersetzt die Liste nie, aber ein neuer Sprint: nie über das Ende hinaus greifen
        let bindung = Binding<[String: String]>(
            get: { eingaben.indices.contains(nummer) ? eingaben[nummer] : [:] },
            set: { if eingaben.indices.contains(nummer) { eingaben[nummer] = $0 } })
        return VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Aufgabe \(nummer + 1) von \(sprint.aufgaben.count) · \(aufgabe.gruppe) › \(aufgabe.artTitel)").etikett()
                    .accessibilityAddTraits(.isHeader)
                Text(teil?.punkteText ?? "\(sprint.punkte) Punkte").font(.footnote).monospacedDigit().foregroundStyle(Color.sumiMittel)
            }
            if let html = aufgabe.frageHtml { InhaltAnsicht(html: html) }
            RechenfelderAnsicht(aufgabe: aufgabe, eingaben: bindung, ergebnis: teil?.felder, fokus: $fokus, praefix: "\(nummer)-")
            if let teil, let html = teil.rechenwegHtml {
                if teil.felder.allSatisfy(\.richtig) {  // ganz richtig: der Rechenweg bleibt zugeklappt
                    RechnenAufklapper(titel: "Rechenweg", html: html)
                } else {
                    Text("Rechenweg").etikett()
                    InhaltAnsicht(html: html)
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
            fehlerzeile
            knopf("Neuer Sprint", aktion: starten).padding(.top, 8)
        }
        .karte()
    }

    @ViewBuilder private var fehlerzeile: some View {
        if let meldung {
            Label(meldung, systemImage: "exclamationmark.circle").font(.subheadline).foregroundStyle(Color.beni)
        }
    }

    private func knopf(_ titel: String, aktion: @escaping () -> Void) -> some View {
        Button(action: aktion) {
            Group { if laeuft { ProgressView() } else { Text(titel) } }.frame(maxWidth: .infinity)
        }
        .buttonStyle(SakuKnopf(gefuellt: true))
        .controlSize(.large)
        .disabled(laeuft)
    }

    private func starten() {
        laeuft = true
        Task {
            defer { laeuft = false }
            do {
                let neu: Rechnen.Sprint = try await sitzung.hole("rechnen/sprint/neu")
                (eingaben, ergebnis, meldung) = (Array(repeating: [:], count: neu.aufgaben.count), nil, nil)
                ende = Date().addingTimeInterval(Double(neu.minuten * 60))
                sprint = neu
            } catch {
                if !abgebrochen(error) { meldung = fehlertext(error) }
            }
        }
    }

    private func abgeben() {
        guard let sprint, ergebnis == nil, !laeuft else { return }
        rechnenTastaturSchliessen()
        laeuft = true
        Task {
            defer { laeuft = false }
            do {
                let neu: Rechnen.Sprintergebnis = try await sitzung.sende("rechnen/sprint/abgeben", sprint.abgabe(eingaben))
                meldung = nil
                ergebnis = neu
                AccessibilityNotification.Announcement("\(neu.punkteText). \(neu.noteText)").post()
            } catch {
                if !abgebrochen(error) { meldung = fehlertext(error) }
            }
        }
    }
}
