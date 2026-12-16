import SwiftUI

/// Der Mini-Test einer Station: Teilaufgabe für Teilaufgabe, am Ende auswerten und das Ergebnis mit dem Satz des Servers.
struct LernpfadTestAnsicht: View {
    let station: Int
    @Environment(Sitzung.self) private var sitzung
    @State private var lauf: LernpfadTestlauf?
    /// Zählt die Versuche: „Noch einmal“ holt einen neuen Mini-Test.
    @State private var anlauf = 0

    var body: some View {
        Laden(kennung: anlauf) { try await laden() } inhalt: { lauf in
            LernpfadTestInhalt(lauf: lauf) {
                self.lauf = nil
                anlauf += 1
            }
        }
        .background(Color.washi)
        .navigationTitle("Mini-Test")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// Laden ruft bei jedem Öffnen des Reiters. Der Aufruf an den Server öffnet aber einen Mini-Test, sobald keiner mehr
    /// läuft: deshalb nur, solange hier noch keiner steht. So bleibt auch das Ergebnis stehen.
    private func laden() async throws -> LernpfadTestlauf {
        if let lauf { return lauf }
        let neu = LernpfadTestlauf.fuer(try await sitzung.hole("michi/\(station)/test"), sitzung: sitzung)
        lauf = neu
        return neu
    }
}

private struct LernpfadTestInhalt: View {
    let lauf: LernpfadTestlauf
    let nochEinmal: () -> Void

    var body: some View {
        if let ergebnis = lauf.ergebnis {
            LernpfadErgebnisAnsicht(ergebnis: ergebnis, station: lauf.test.station.id, nochEinmal: nochEinmal)
        } else if lauf.test.aufgaben.isEmpty {
            ContentUnavailableView {
                Label("Kein Mini-Test", systemImage: "checklist")
            } description: {
                Text(lauf.test.leer ?? "")
            }
        } else {
            // jede Teilaufgabe beginnt oben und mit frischen Ansichten
            LernpfadTestAufgabe(lauf: lauf).id(lauf.aufgabe.id)
        }
    }
}

/// Eine Teilaufgabe des Mini-Tests. Was der Server prüfen kann, bekommt „Prüfen“ und danach vorbelegte Punkte; bei allem
/// anderen deckt man die Lösung auf und vergibt sich die Punkte selbst.
private struct LernpfadTestAufgabe: View {
    @Bindable var lauf: LernpfadTestlauf

    private var aufgabe: LernpfadTest.Aufgabe { lauf.aufgabe }
    private var t: Teilaufgabe { aufgabe.teilaufgabe }
    private var blatt: LernpfadTestlauf.Blatt { lauf.blatt }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if lauf.nr == 0 { Text(lauf.test.anleitung).font(.subheadline).karte() }
                kopf
                TeilaufgabeAnsicht(teilaufgabe: t)
                // nach dem Prüfen oder Vergleichen steht die Eingabe fest, wie im Web
                AntwortEingabe(antwort: t.antwort, wert: $lauf.blaetter[lauf.nr].wert, marken: blatt.pruefung.map { $0.marken ?? [] })
                if let pruefung = blatt.pruefung { geprueft(pruefung) } else { werkzeuge }
                if blatt.aufgedeckt, let html = blatt.pruefung?.loesungHtml ?? aufgabe.loesungHtml {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Lösung").etikett()
                        InhaltAnsicht(html: html)
                    }
                }
                if !aufgabe.serverPrueft || blatt.pruefung != nil {
                    LernpfadPunkte(punkte: $lauf.blaetter[lauf.nr].punkte, moeglich: t.punkte ?? 0)
                }
            }
            .padding(16)
            .frame(maxWidth: 760, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.immediately)
        .safeAreaInset(edge: .bottom) { leiste }
    }

    /// Tastatur weg, dann der Aufruf: sonst verdeckt sie, was er zeigt.
    private func tun(_ arbeit: @escaping @MainActor () async -> Void) {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        Task { await arbeit() }
    }

    private var kopf: some View {
        let anzahl = lauf.test.aufgaben.count
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 12) {
                ProgressView(value: Double(lauf.nr + 1), total: Double(anzahl)).tint(Color.shu)
                Text("\(lauf.nr + 1) / \(anzahl)").font(.footnote).monospacedDigit().foregroundStyle(Color.sumiMittel)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Teilaufgabe")
            .accessibilityValue("\(lauf.nr + 1) von \(anzahl)")
            Text([t.kennung, t.punkteText].compactMap { $0 }.joined(separator: " · "))
                .font(.subheadline.weight(.medium)).foregroundStyle(Color.sumiMittel)
        }
    }

    /// Vor dem Prüfen: prüfen oder vergleichen, bei SQL die Beispieldaten, sonst die Lösung aufdecken.
    @ViewBuilder private var werkzeuge: some View {
        VStack(alignment: .leading, spacing: 8) {
            if aufgabe.art != "selbst" {
                HStack(spacing: 12) {
                    Button(aufgabe.serverPrueft ? "Prüfen" : "Mit der Lösung vergleichen") { tun { await lauf.pruefen() } }
                        .buttonStyle(SakuKnopf())
                    if lauf.laeuft { ProgressView() }
                }
            }
            if t.antwort.sandbox {
                Button { tun { await lauf.tabellenZeigen() } } label: { Label("Tabellen ansehen", systemImage: "tablecells") }
                    .frame(minHeight: 44)
            }
            if !aufgabe.serverPrueft, !blatt.aufgedeckt {
                Button("Lösung aufdecken") { lauf.aufdecken() }.buttonStyle(SakuKnopf())
            }
            if let hinweis = aufgabe.hinweis { Text(hinweis).font(.footnote).foregroundStyle(Color.sumiMittel) }
        }
        .disabled(lauf.laeuft)
        if let tabellen = blatt.tabellen { InhaltAnsicht(html: tabellen) }
    }

    /// Nach dem Prüfen: was der Server dazu sagt, bei Freitext der Stichpunkt-Abgleich.
    @ViewBuilder private func geprueft(_ pruefung: LernpfadPruefung) -> some View {
        if let hinweis = pruefung.hinweis {
            Label(hinweis, systemImage: pruefung.fehler ? "xmark.circle" : "checkmark.circle")
                .font(.footnote).foregroundStyle(pruefung.fehler ? Color.beni : Color.sumiMittel)
        }
        if let abgleich = pruefung.abgleichHtml { InhaltAnsicht(html: abgleich) }
    }

    private var leiste: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let meldung = lauf.meldung {
                Label(meldung, systemImage: "exclamationmark.triangle").font(.footnote).foregroundStyle(Color.beni)
            }
            HStack(spacing: 12) {
                if lauf.nr > 0 { Button("Zurück") { lauf.zeige(lauf.nr - 1) }.buttonStyle(SakuKnopf()) }
                Spacer()
                if lauf.letzte {
                    Button("Auswerten") { tun { await lauf.auswerten() } }.buttonStyle(SakuKnopf(gefuellt: true))
                } else {
                    Button("Weiter") { lauf.zeige(lauf.nr + 1) }.buttonStyle(SakuKnopf(gefuellt: true))
                }
            }
            .disabled(lauf.laeuft)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .frame(maxWidth: 760)
        .frame(maxWidth: .infinity)
        .background(.bar)
    }
}

/// Punkte einer Teilaufgabe: vom Prüfen vorbelegt oder noch offen, in halben Schritten einstellbar wie im Web.
private struct LernpfadPunkte: View {
    @Binding var punkte: Double?
    let moeglich: Double

    private var stand: String { punkte.map { "\(Self.zahl($0)) von \(Self.zahl(moeglich))" } ?? "noch offen" }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Stepper {
                HStack(alignment: .firstTextBaseline) {
                    Text("Deine Punkte")
                    Spacer(minLength: 8)
                    Text(stand).fontWeight(.semibold).monospacedDigit()
                }
            } onIncrement: {
                punkte = min(moeglich, (punkte ?? 0) + 0.5)
            } onDecrement: {
                punkte = max(0, (punkte ?? 0) - 0.5)
            }
            .accessibilityValue(stand)
            HStack(spacing: 8) {
                Button("Keine") { punkte = 0 }.buttonStyle(SakuKnopf(gefuellt: punkte == 0))
                    .accessibilityAddTraits(punkte == 0 ? .isSelected : [])
                Button("Alle") { punkte = moeglich }.buttonStyle(SakuKnopf(gefuellt: punkte == moeglich))
                    .accessibilityAddTraits(punkte == moeglich ? .isSelected : [])
            }
        }
        .karte()
    }

    /// „4,5“, „8“
    private static func zahl(_ wert: Double) -> String {
        wert.formatted(.number.precision(.fractionLength(0...1)).locale(Locale(identifier: "de_DE")))
    }
}

/// Nach dem Auswerten: wie es ausging und wie es weitergeht, in den Sätzen des Servers.
private struct LernpfadErgebnisAnsicht: View {
    let ergebnis: LernpfadErgebnis
    let station: Int
    let nochEinmal: () -> Void
    @Environment(Wegweiser.self) private var wegweiser

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(ergebnis.titel).font(.titel).foregroundStyle(Color.sumi).accessibilityAddTraits(.isHeader)
                VStack(alignment: .leading, spacing: 2) {
                    Text(ergebnis.punkte).font(.title3).monospacedDigit()
                    Text("(\(ergebnis.noetig))").font(.footnote).monospacedDigit().foregroundStyle(Color.sumiMittel)
                }
                Text(ergebnis.text)
                VStack(spacing: 8) {
                    ForEach(Array(ergebnis.weiter.enumerated()), id: \.offset) { nr, verweis in
                        Button { oeffne(verweis.pfad) } label: { Text(verweis.titel).frame(maxWidth: .infinity) }
                            .buttonStyle(SakuKnopf(gefuellt: nr == 0))
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: 760, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
    }

    /// „Noch einmal“ zeigt auf den Mini-Test dieser Station, und der steht schon vorn: hier einen neuen holen.
    /// Alles andere öffnet der Wegweiser, auch die nächste Station und den Pfad.
    private func oeffne(_ pfad: String) {
        if let ziel = Ziel(pfad: pfad), LernpfadOrt.weg(ziel).last == .test(station) {
            nochEinmal()
        } else {
            wegweiser.oeffne(pfad)
        }
    }
}
