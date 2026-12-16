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
                    SakuSeite(titel: "Einstellungen") {
                        SakuKopf(bild: "willkommen", kanji: "咲", wort: "Saku", titel: "Einstellungen", schmal: true)
                        abschnitte(stand)
                    }
                }
            }
        }
    }

    @ViewBuilder private func abschnitte(_ stand: Einstellungen) -> some View {
        if let fehler { SakuHinweis(fehler, art: .fehler) }
        SakuAbschnitt("Ausbildung", fuss: "Der Beruf bestimmt die Prüfungsbereiche der AP2. Der Prüfungsteil legt fest, was Heute, Lernpfad, Üben und Prüfung zeigen.") {
            SakuGruppe {
                auswahl("Ausbildungsberuf", wert(stand, \.beruf, "beruf") { $0 }, stand.berufe)
                auswahl("Prüfungsteil", wert(stand, \.teil, "teil") { $0 }, stand.teile)
            }
        }
        .padding(.top, 8)
        ForEach(stand.termine) { termin in
            SakuAbschnitt("Termin der \(termin.teil)", zusatz: termin.gewaehlt ? "gewählt" : "nicht gewählt",
                          fuss: termin.gewaehlt ? "Danach richten sich Countdown, Tagesziel und das längste Wiederholungsintervall."
                              : "Zählt, sobald du oben zu \(termin.teil) wechselst.") {
                SakuGruppe { self.termin(termin) }
            }
            .padding(.top, 8)
        }
        SakuAbschnitt("Lernen", fuss: "So viele Punkte brauchst du im Mini-Test einer Station, damit die nächste frei wird. Die Rechenaufgaben sind ein kleines Ziel neben den Teilaufgaben, Heute zeigt den Fortschritt. In den letzten Tagen vor der Prüfung kommen keine neuen Teilaufgaben mehr, nur Simulationen und Wiederholungen.") {
            SakuGruppe {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("Mini-Test bestanden ab")
                        Spacer(minLength: 12)
                        Text("\(Int((stand.stationstestSchwelle * 100).rounded())) %").monospacedDigit().foregroundStyle(Color.sumiMittel)
                    }
                    Slider(value: wert(stand, \.stationstestSchwelle, "stationstest_schwelle") { String(format: "%.2f", $0) }, in: 0.5...1, step: 0.05)
                        .accessibilityLabel("Mini-Test bestanden ab")
                        .accessibilityValue("\(Int((stand.stationstestSchwelle * 100).rounded())) Prozent")
                }
                .zeile()
                Stepper(value: wert(stand, \.rechnenZiel, "rechnen_ziel") { String($0) }, in: 0...50) {
                    zahl("Rechenaufgaben am Tag", stand.rechnenZiel == 0 ? "aus" : "\(stand.rechnenZiel)")
                }
                .zeile()
                Stepper(value: wert(stand, \.pufferTage, "puffer_tage") { String($0) }, in: 0...60) {
                    zahl("Puffer vor der Prüfung", stand.pufferTage == 1 ? "1 Tag" : "\(stand.pufferTage) Tage")
                }
                .zeile()
            }
        }
        .padding(.top, 8)
        SakuAbschnitt("Darstellung", fuss: "Dunkel ist der Hauptlook. System folgt der Einstellung deines Geräts.") {
            Picker("Farbschema", selection: wert(stand, \.farbschema, "farbschema") { $0 }) {
                ForEach(stand.farbschemas) { Text($0.name).tag($0.wert) }
            }
            .pickerStyle(.segmented)
        }
        .padding(.top, 8)
        SakuAbschnitt("Server") {
            SakuGruppe {
                SakuZeile("Adresse", text: sitzung.server?.absoluteString ?? sitzung.adresse, pfeil: false).accessibilityElement(children: .combine)
                SakuZeile("Sensei", text: sitzung.senseiBereit ? "bereit" : "aus, auf dem Server fehlt der Schlüssel", pfeil: false)
                    .accessibilityElement(children: .combine)
                heikel("Abmelden") { Task { await sitzung.abmelden() } }
            }
        }
        .padding(.top, 8)
    }

    /// Datum eines Prüfungsteils: ändern oder entfernen; ohne Datum die IHK-Termine als Vorschlag oder ein eigenes.
    @ViewBuilder private func termin(_ termin: Einstellungen.Termin) -> some View {
        Text(termin.info).monospacedDigit().zeile()
        if let datum = termin.datum.flatMap(Tagesdatum.datum) {
            DatePicker("Datum", selection: Binding(get: { datum }, set: { speichere(termin.schluessel, Tagesdatum.text($0)) }), displayedComponents: .date)
                .zeile()
            heikel("Termin entfernen") { speichere(termin.schluessel, "") }
        } else if offen == termin.schluessel {
            DatePicker("Datum", selection: $wahl, in: Date()..., displayedComponents: .date).zeile()
            Button {
                speichere(termin.schluessel, Tagesdatum.text(wahl))
                offen = nil
            } label: {
                Text("Übernehmen").fontWeight(.medium).zeile()
            }
            .buttonStyle(.zeile)
        } else {
            SakuFluss(abstand: 8, zeilenabstand: 0) {
                ForEach(termin.vorschlaege) { vorschlag in
                    SakuChip(titel: "\(vorschlag.name) · \(vorschlag.anzeige)") { speichere(termin.schluessel, vorschlag.datum) }
                }
                SakuChip(titel: "Eigenes Datum") { offen = termin.schluessel }
            }
            .padding(.horizontal, SakuMass.rand).padding(.vertical, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// Zeile mit einer Wahl aus wenigen: tippen öffnet das Menü von iOS.
    private func auswahl(_ titel: String, _ bindung: Binding<String>, _ optionen: [Einstellungen.Option]) -> some View {
        Menu {
            Picker(titel, selection: bindung) {
                ForEach(optionen) { Text($0.name).tag($0.wert) }
            }
        } label: {
            let name = Text(titel).foregroundStyle(Color.sumi)
            let gewaehlt = HStack(spacing: 8) {
                Text(optionen.first { $0.wert == bindung.wrappedValue }?.name ?? "").foregroundStyle(Color.sumiMittel)
                Image(systemName: "chevron.up.chevron.down").font(.footnote.weight(.semibold)).foregroundStyle(Color.sumiMittel).accessibilityHidden(true)
            }
            // passt beides nicht in eine Zeile (langer Beruf, große Schrift), steht die Wahl unter dem Namen
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    name.lineLimit(1)
                    Spacer(minLength: 8)
                    gewaehlt.lineLimit(1)
                }
                VStack(alignment: .leading, spacing: 2) {
                    name
                    gewaehlt
                }
            }
            .multilineTextAlignment(.leading)
            .zeile()
            .contentShape(Rectangle())
        }
    }

    /// Beschriftung eines Zählers: der Name, darunter der Wert in Worten.
    private func zahl(_ titel: String, _ wert: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(titel)
            Text(wert).kleinGedaempft()
        }
    }

    /// Was etwas wegnimmt (abmelden, Termin entfernen), steht in Karmin.
    private func heikel(_ titel: String, aktion: @escaping () -> Void) -> some View {
        Button(role: .destructive, action: aktion) { Text(titel).foregroundStyle(Color.beni).zeile() }.buttonStyle(.zeile)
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
