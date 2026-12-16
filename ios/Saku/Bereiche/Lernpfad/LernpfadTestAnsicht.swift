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
            SakuLeer("Kein Mini-Test.", text: lauf.test.leer, kanji: "道")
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
        SakuSeite(titel: "Mini-Test") {
            kopf
            if lauf.nr == 0 { SakuHinweis(lauf.test.anleitung) }
            TeilaufgabeAnsicht(teilaufgabe: t)
            // nach dem Prüfen oder Vergleichen steht die Eingabe fest, wie im Web
            AntwortEingabe(antwort: t.antwort, wert: $lauf.blaetter[lauf.nr].wert, marken: blatt.pruefung.map { $0.marken ?? [] })
            if let pruefung = blatt.pruefung { geprueft(pruefung) } else { werkzeuge }
            if blatt.aufgedeckt, let html = blatt.pruefung?.loesungHtml ?? aufgabe.loesungHtml {
                SakuAbschnitt("Lösung") { InhaltAnsicht(html: html) }.transition(.tusche)
            }
            if !aufgabe.serverPrueft || blatt.pruefung != nil {
                LernpfadPunkte(punkte: $lauf.blaetter[lauf.nr].punkte, moeglich: t.punkte ?? 0)
            }
        }
        .scrollDismissesKeyboard(.immediately)
        .safeAreaInset(edge: .bottom, spacing: 0) { leiste }
    }

    /// Tastatur weg, dann der Aufruf: sonst verdeckt sie, was er zeigt.
    private func tun(_ arbeit: @escaping @MainActor () async -> Void) {
        sakuTastaturSchliessen()
        Task { await arbeit() }
    }

    /// Wo man im Mini-Test steht, als Etikett und feine Linie, darunter die Teilaufgabe.
    private var kopf: some View {
        let anzahl = lauf.test.aufgaben.count
        return VStack(alignment: .leading, spacing: 8) {
            SakuEtikett(kanji: "道", text: "Mini-Test · \(lauf.nr + 1) von \(anzahl)")
            SakuFortschritt(anteil: Double(lauf.nr + 1) / Double(max(anzahl, 1))).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(t.kennung).font(.ueberschrift).accessibilityAddTraits(.isHeader)
                if let punkte = t.punkteText { Text(punkte).kleinGedaempft() }
            }
            .padding(.top, 8)
        }
        .padding(.top, 8)
    }

    /// Vor dem Prüfen: prüfen oder vergleichen, bei SQL die Beispieldaten, sonst die Lösung aufdecken.
    @ViewBuilder private var werkzeuge: some View {
        VStack(alignment: .leading, spacing: 8) {
            if aufgabe.art != "selbst" {
                Button { tun { await lauf.pruefen() } } label: {
                    Group {
                        if lauf.laeuft { ProgressView().tint(Color.sumiMittel) } else { Text(aufgabe.serverPrueft ? "Prüfen" : "Mit der Lösung vergleichen") }
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(SakuKnopf())
            }
            if t.antwort.sandbox {
                Button("Tabellen ansehen") { tun { await lauf.tabellenZeigen() } }.buttonStyle(.verweis)
            }
            if !aufgabe.serverPrueft, !blatt.aufgedeckt {
                Button { bewegt { lauf.aufdecken() } } label: { Text("Lösung aufdecken").frame(maxWidth: .infinity) }.buttonStyle(SakuKnopf())
            }
            if let hinweis = aufgabe.hinweis { Text(hinweis).kleinGedaempft() }
        }
        .disabled(lauf.laeuft)
        if let tabellen = blatt.tabellen { InhaltAnsicht(html: tabellen) }
    }

    /// Nach dem Prüfen: was der Server dazu sagt, bei Freitext der Stichpunkt-Abgleich.
    @ViewBuilder private func geprueft(_ pruefung: LernpfadPruefung) -> some View {
        if let hinweis = pruefung.hinweis { SakuHinweis(hinweis, art: pruefung.fehler ? .fehler : .hinweis) }
        if let abgleich = pruefung.abgleichHtml { InhaltAnsicht(html: abgleich) }
    }

    private var leiste: some View {
        SakuLeiste {
            if let meldung = lauf.meldung { SakuHinweis(meldung, art: .fehler) }
            HStack(spacing: 8) {
                SakuTastaturFertig()
                if lauf.nr > 0 { Button("Zurück") { lauf.zeige(lauf.nr - 1) }.buttonStyle(SakuKnopf()) }
                if lauf.letzte {
                    Button { tun { await lauf.auswerten() } } label: { Text("Auswerten").frame(maxWidth: .infinity) }
                        .buttonStyle(SakuKnopf(gefuellt: true))
                } else {
                    Button { lauf.zeige(lauf.nr + 1) } label: { Text("Weiter").frame(maxWidth: .infinity) }
                        .buttonStyle(SakuKnopf(gefuellt: true))
                }
            }
            .disabled(lauf.laeuft)
        }
    }
}

/// Punkte einer Teilaufgabe: vom Prüfen vorbelegt oder noch offen, in halben Schritten einstellbar wie im Web.
private struct LernpfadPunkte: View {
    @Binding var punkte: Double?
    let moeglich: Double

    private var stand: String { punkte.map { "\(Self.zahl($0)) von \(Self.zahl(moeglich))" } ?? "noch offen" }

    var body: some View {
        SakuAbschnitt("Deine Punkte") {
            // bei großer Schrift steht der Zähler unter dem Stand statt daneben
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    zahl
                    Spacer(minLength: 0)
                    zaehler
                }
                VStack(alignment: .leading, spacing: 8) {
                    zahl
                    zaehler
                }
            }
            HStack(spacing: 8) {
                Button { punkte = 0 } label: { Text("Keine").frame(maxWidth: .infinity) }.buttonStyle(SakuKnopf(gefuellt: punkte == 0))
                    .accessibilityAddTraits(punkte == 0 ? .isSelected : [])
                Button { punkte = moeglich } label: { Text("Alle").frame(maxWidth: .infinity) }.buttonStyle(SakuKnopf(gefuellt: punkte == moeglich))
                    .accessibilityAddTraits(punkte == moeglich ? .isSelected : [])
            }
        }
        .karte()
    }

    private var zahl: some View {
        Text(stand).font(.system(.title2, weight: .light)).monospacedDigit().foregroundStyle(punkte == nil ? Color.sumiMittel : Color.sumi)
            .accessibilityHidden(true)
    }

    private var zaehler: some View {
        Stepper("Deine Punkte") {
            punkte = min(moeglich, (punkte ?? 0) + 0.5)
        } onDecrement: {
            punkte = max(0, (punkte ?? 0) - 0.5)
        }
        .labelsHidden()
        .accessibilityValue(stand)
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
        SakuSeite(titel: "Mini-Test") {
            // bestanden: das Bild der Belohnung wie bei 満開 und 合格
            SakuKopf(bild: ergebnis.bestanden ? "mankai" : "michi", kanji: "道", wort: "Mini-Test", titel: ergebnis.titel) {
                Text(ergebnis.punkte).font(.system(.title2, weight: .light)).monospacedDigit().padding(.top, 4)
                Text(ergebnis.noetig).font(.subheadline).monospacedDigit().opacity(0.85)
            }
            Text(ergebnis.text).padding(.top, 8)
            VStack(spacing: 8) {
                ForEach(Array(ergebnis.weiter.enumerated()), id: \.offset) { nr, verweis in
                    Button { oeffne(verweis.pfad) } label: { Text(verweis.titel).frame(maxWidth: .infinity) }
                        .buttonStyle(SakuKnopf(gefuellt: nr == 0))
                }
            }
            .padding(.top, 8)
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
