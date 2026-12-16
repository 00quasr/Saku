import SwiftUI

/// Einstieg in den Bereich Einstellungen (Reiter in Bereiche.swift): Ausbildung, Prüfungstermine, Lernen, Darstellung
/// und der Server. Jede Änderung speichert sofort; der Server antwortet mit dem neuen Stand.
struct EinstellungenAnsicht: View {
    @Environment(Sitzung.self) private var sitzung
    /// Der geladene Stand, eine gerade gemachte Änderung oder die Antwort des Servers darauf.
    @State private var stand: Einstellungen?
    @State private var fehler: String?
    /// Speichern der Reihe nach: schnelle Änderungen kommen in der Reihenfolge an, in der sie gemacht wurden.
    @State private var speichern: Task<Void, Never>?
    @State private var aenderung = 0
    /// Termin, für den gerade ein eigenes Datum gewählt wird.
    @State private var offen: String?
    @State private var wahl = Date()

    var body: some View {
        let stand = stand  // hier gelesen, damit die Ansicht dem neuen Stand folgt
        NavigationStack {
            Laden {
                self.stand = try await sitzung.hole("einstellungen") as Einstellungen
            } inhalt: { _ in
                if let stand {
                    Form { abschnitte(stand).listRowBackground(Color.washiHell) }
                        .scrollContentBackground(.hidden)
                        .background(Color.washi)
                }
            }
            .navigationTitle("Einstellungen")
        }
    }

    @ViewBuilder private func abschnitte(_ stand: Einstellungen) -> some View {
        if let fehler {
            Section { Text(fehler).foregroundStyle(Color.beni) }
        }
        Section {
            Picker("Ausbildungsberuf", selection: wert(stand, \.beruf, "beruf") { $0 }) {
                ForEach(stand.berufe) { Text($0.name).tag($0.wert) }
            }
            Picker("Prüfungsteil", selection: wert(stand, \.teil, "teil") { $0 }) {
                ForEach(stand.teile) { Text($0.name).tag($0.wert) }
            }
        } header: {
            Text("Ausbildung")
        } footer: {
            Text("Der Beruf bestimmt die Prüfungsbereiche der AP2. Der Prüfungsteil legt fest, was Heute, Lernpfad, Üben und Prüfung zeigen.")
        }
        ForEach(stand.termine) { termin in
            Section {
                self.termin(termin)
            } header: {
                Text("Termin der \(termin.teil) · \(termin.gewaehlt ? "gewählt" : "nicht gewählt")")
            } footer: {
                Text(termin.gewaehlt ? "Danach richten sich Countdown, Tagesziel und das längste Wiederholungsintervall."
                     : "Zählt, sobald du oben zu \(termin.teil) wechselst.")
            }
        }
        Section {
            Stepper(value: wert(stand, \.pufferTage, "puffer_tage") { String($0) }, in: 0...60) {
                LabeledContent("Puffer vor der Prüfung", value: stand.pufferTage == 1 ? "1 Tag" : "\(stand.pufferTage) Tage")
            }
        } footer: {
            Text("In diesen letzten Tagen kommen keine neuen Teilaufgaben mehr, nur Simulationen und Wiederholungen.")
        }
        Section {
            VStack(alignment: .leading) {
                LabeledContent("Mini-Test bestanden ab", value: "\(Int((stand.stationstestSchwelle * 100).rounded())) %")
                Slider(value: wert(stand, \.stationstestSchwelle, "stationstest_schwelle") { String(format: "%.2f", $0) }, in: 0.5...1, step: 0.05)
                    .accessibilityLabel("Mini-Test bestanden ab")
                    .accessibilityValue("\(Int((stand.stationstestSchwelle * 100).rounded())) Prozent")
            }
            Stepper(value: wert(stand, \.rechnenZiel, "rechnen_ziel") { String($0) }, in: 0...50) {
                LabeledContent("Rechenaufgaben am Tag", value: stand.rechnenZiel == 0 ? "aus" : "\(stand.rechnenZiel)")
            }
        } header: {
            Text("Lernen")
        } footer: {
            Text("So viele Punkte brauchst du im Mini-Test einer Station, damit die nächste frei wird. Die Rechenaufgaben sind ein kleines Ziel neben den Teilaufgaben, Heute zeigt den Fortschritt.")
        }
        Section {
            Picker("Farbschema", selection: wert(stand, \.farbschema, "farbschema") { $0 }) {
                ForEach(stand.farbschemas) { Text($0.name).tag($0.wert) }
            }
            .pickerStyle(.segmented)
        } header: {
            Text("Darstellung")
        } footer: {
            Text("Dunkel ist der Hauptlook. System folgt der Einstellung deines Geräts.")
        }
        Section {
            LabeledContent("Adresse", value: sitzung.server?.absoluteString ?? sitzung.adresse)
            LabeledContent("Sensei", value: sitzung.senseiBereit ? "bereit" : "aus, auf dem Server fehlt der Schlüssel")
            Button("Abmelden", role: .destructive) { Task { await sitzung.abmelden() } }
        } header: {
            Text("Server")
        }
    }

    /// Datum eines Prüfungsteils: ändern oder entfernen; ohne Datum die IHK-Termine als Vorschlag oder ein eigenes.
    @ViewBuilder private func termin(_ termin: Einstellungen.Termin) -> some View {
        Text(termin.info).monospacedDigit()
        if let datum = termin.datum.flatMap(Tagesdatum.datum) {
            DatePicker("Datum", selection: Binding(get: { datum }, set: { speichere(termin.schluessel, Tagesdatum.text($0)) }), displayedComponents: .date)
            Button("Termin entfernen", role: .destructive) { speichere(termin.schluessel, "") }
        } else if offen == termin.schluessel {
            DatePicker("Datum", selection: $wahl, in: Date()..., displayedComponents: .date)
            Button("Übernehmen") {
                speichere(termin.schluessel, Tagesdatum.text(wahl))
                offen = nil
            }
        } else {
            ForEach(termin.vorschlaege) { vorschlag in
                Button("\(vorschlag.name) · \(vorschlag.anzeige)") { speichere(termin.schluessel, vorschlag.datum) }
            }
            Button("Eigenes Datum eintragen") { offen = termin.schluessel }
        }
    }

    /// Bindung an einen Wert: zeigt die Änderung sofort und speichert sie unter dem Schlüssel des Servers.
    private func wert<W>(_ stand: Einstellungen, _ pfad: WritableKeyPath<Einstellungen, W>, _ schluessel: String,
                         text: @escaping (W) -> String) -> Binding<W> {
        Binding {
            stand[keyPath: pfad]
        } set: { neu in
            self.stand?[keyPath: pfad] = neu
            speichere(schluessel, text(neu))
        }
    }

    private func speichere(_ schluessel: String, _ wert: String) {
        aenderung += 1
        let meine = aenderung, davor = speichern
        speichern = Task {
            await davor?.value
            do {
                let neu: Einstellungen = try await sitzung.sende("einstellungen/\(schluessel)", ["wert": wert])
                fehler = nil
                if meine == aenderung { stand = neu }  // sonst ist eine spätere Änderung unterwegs: ihre Antwort gilt
                if schluessel == "farbschema" { await sitzung.auffrischen() }
            } catch {
                guard !abgebrochen(error) else { return }
                fehler = fehlertext(error)
                // abgelehnt: zeigen, was auf dem Server wirklich gilt
                if meine == aenderung, let geltend: Einstellungen = try? await sitzung.hole("einstellungen") { stand = geltend }
            }
        }
    }
}
