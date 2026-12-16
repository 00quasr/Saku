// Eingabe für jede Antwortart einer Teilaufgabe (Modelle/Antwort.swift), unabhängig vom Kartenfluss: Üben, Simulation, Mini-Test.
// Benutzen: `AntwortEingabe(antwort: teilaufgabe.antwort, wert: $wert)` mit `@State var wert = AntwortWert(fuer: teilaufgabe.antwort)`;
// nach dem Prüfen zeigt `marken:` je Option richtig oder falsch und sperrt die Eingabe.

import SwiftUI

struct AntwortEingabe: View {
    let antwort: Antwort
    @Binding var wert: AntwortWert
    var marken: [AntwortMarke]? = nil
    @ScaledMetric private var codeHoehe: CGFloat = 200
    @FocusState private var fokus: Feld?
    @State private var codeFokus = false

    private enum Feld: Hashable { case zahl, text, zelle(Int, Int) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            switch antwort.art {
            case .einfach, .mehrfach: auswahl
            case .reihenfolge: reihenfolge
            case .zuordnung: zuordnung
            case .zahl: zahl
            case .tabelle: tabelle
            case .code, .sql: code
            case .frei: freitext
            }
        }
        // nicht .disabled: das graute auch die Marken aus
        .allowsHitTesting(marken == nil)
    }

    private func marke(_ wert: String) -> AntwortMarke? {
        marken?.first { $0.wert == wert }
    }

    // MARK: Auswahl

    @ViewBuilder private var auswahl: some View {
        let einfach = antwort.art == .einfach
        Text(einfach ? "Eine Antwort wählen" : "Alle zutreffenden wählen").etikett()
        ForEach(antwort.optionen) { option in
            let gewaehlt = wert.wahl.contains(option.wert)
            Button {
                let neu = einfach ? [option.wert] : gewaehlt ? wert.wahl.filter { $0 != option.wert } : wert.wahl + [option.wert]
                wert.wahl = antwort.optionen.map(\.wert).filter(neu.contains)  // in der Reihenfolge der Aufgabe, wie das Formular im Web
            } label: {
                Optionszeile(option: option, marke: marke(option.wert), gewaehlt: gewaehlt,
                             symbol: einfach ? (gewaehlt ? "largecircle.fill.circle" : "circle") : (gewaehlt ? "checkmark.square.fill" : "square")) {
                    EmptyView()
                }
            }
            .buttonStyle(.zeile)
            .accessibilityAddTraits(gewaehlt ? .isSelected : [])
        }
    }

    // MARK: Reihenfolge und Zuordnung

    @ViewBuilder private var reihenfolge: some View {
        Text("Reihenfolge: Platz 1 bis \(antwort.optionen.count) wählen").etikett()
        ForEach(antwort.optionen) { option in
            Optionszeile(option: option, marke: marke(option.wert)) {
                Wahlfeld(titel: "Platz für \(option.wert)", wahl: eintrag(\.position, option.wert), leer: "–",
                         optionen: antwort.optionen.indices.map { ("\($0 + 1)", "\($0 + 1)") })
            }
        }
    }

    @ViewBuilder private var zuordnung: some View {
        Text("Zuordnen").etikett()
        ForEach(antwort.optionen) { option in
            Optionszeile(option: option, marke: marke(option.wert), darunter: true) {
                Wahlfeld(titel: "Ziel für \(option.wert)", wahl: eintrag(\.ziel, option.wert), leer: "Zuordnen", breit: true,
                         optionen: antwort.ziele.map { ($0.wert, "\($0.wert) · \($0.text)") })
            }
        }
    }

    /// Platz oder Ziel einer Option; „–“ (leer) nimmt den Eintrag wieder heraus.
    private func eintrag(_ feld: WritableKeyPath<AntwortWert, [String: String]>, _ option: String) -> Binding<String> {
        Binding { wert[keyPath: feld][option] ?? "" } set: { wert[keyPath: feld][option] = $0.isEmpty ? nil : $0 }
    }

    // MARK: Zahl, Text, Code

    @ViewBuilder private var zahl: some View {
        Text("Dein Ergebnis").etikett()
        HStack(spacing: 12) {
            // nicht der Ziffernblock: der Server versteht auch „-3“, „2^16“ und „2,18e14“
            TextField("Zahl", text: $wert.zahl)
                .keyboardType(.numbersAndPunctuation).autocorrectionDisabled().textInputAutocapitalization(.never)
                .monospacedDigit().focused($fokus, equals: .zahl).eingabefeld(fokus: fokus == .zahl).frame(maxWidth: 220)
                .accessibilityLabel("Dein Ergebnis")
            if !antwort.einheit.isEmpty { Text(antwort.einheit).foregroundStyle(Color.sumiMittel) }
            Markenzeichen(marke: marke("zahl"))
        }
    }

    @ViewBuilder private var freitext: some View {
        Text("Deine Antwort").etikett()
        TextField("Überleg dir die Antwort oder tipp sie ein.", text: $wert.text, axis: .vertical)
            .lineLimit(4...16).focused($fokus, equals: .text).padding(.vertical, 12).eingabefeld(fokus: fokus == .text)
            .accessibilityLabel("Deine Antwort")
    }

    @ViewBuilder private var code: some View {
        let titel = antwort.art == .sql ? "Deine SQL-Anweisung" : "Dein Code"
        Text(titel).etikett()
        AntwortCodeFeld(text: $wert.text, titel: titel, fokus: $codeFokus).frame(height: codeHoehe).padding(.vertical, 4).eingabefeld(fokus: codeFokus)
    }

    // MARK: Tabelle

    @ViewBuilder private var tabelle: some View {
        Text("Tabelle ausfüllen").etikett()
        // als Raster, wenn es in die Breite passt; sonst je Zeile ein Block mit den Feldern untereinander. Ein Raster, das
        // seitlich scrollt, ließe die Tastatur das Feld verdecken: iOS rückt nur im innersten ScrollView nach
        ViewThatFits(in: .horizontal) {
            Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 8) {
                ForEach(Array(antwort.zeilen.enumerated()), id: \.offset) { z, zeile in
                    GridRow {
                        ForEach(Array(zeile.enumerated()), id: \.offset) { s, vorgabe in
                            if z == 0 {
                                Text(vorgabe).etikett()
                            } else if vorgabe.isEmpty {
                                feld(z, s).frame(minWidth: 140)
                            } else {
                                Text(vorgabe).foregroundStyle(Color.sumi)
                            }
                        }
                    }
                }
            }
            VStack(alignment: .leading, spacing: SakuMass.rand) {
                ForEach(Array(antwort.zeilen.enumerated().dropFirst()), id: \.offset) { z, zeile in
                    VStack(alignment: .leading, spacing: 8) {
                        let vorgaben = zeile.filter { !$0.isEmpty }
                        Text(vorgaben.isEmpty ? "Zeile \(z)" : vorgaben.joined(separator: " · ")).font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.sumi)
                        ForEach(Array(zeile.enumerated()), id: \.offset) { s, vorgabe in
                            if vorgabe.isEmpty {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(spalte(s)).etikett().accessibilityHidden(true)  // das Feld nennt die Spalte selbst
                                    feld(z, s)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private func spalte(_ s: Int) -> String {
        antwort.zeilen.first.flatMap { $0.indices.contains(s) && !$0[s].isEmpty ? $0[s] : nil } ?? "Spalte \(s + 1)"
    }

    private func feld(_ z: Int, _ s: Int) -> some View {
        TextField("", text: zelle(z, s)).focused($fokus, equals: .zelle(z, s)).eingabefeld(fokus: fokus == .zelle(z, s))
            .accessibilityLabel("\(spalte(s)), Zeile \(z)")
    }

    /// Eine Zelle der Tabelle; der ganze Stand steht als Markdown in `wert.text`, wie der Server ihn speichert.
    private func zelle(_ z: Int, _ s: Int) -> Binding<String> {
        Binding {
            antwort.tabelle(aus: wert.text)[z][s]
        } set: { neu in
            var zeilen = antwort.tabelle(aus: wert.text)
            zeilen[z][s] = neu.replacingOccurrences(of: "|", with: "/").replacingOccurrences(of: "\n", with: " ")  // | trennt die Zellen
            wert.text = Antwort.markdown(zeilen)
        }
    }
}

private extension AntwortEingabe {
    /// Große Zeile einer Option: Zeichen der Auswahl, Ziffer oder Buchstabe, Text, dahinter oder darunter ein Zusatz (Platz, Ziel)
    /// und nach dem Prüfen die Marke. Rahmen und Fläche sagen dasselbe wie Zeichen und Marke, nie allein.
    struct Optionszeile<Zusatz: View>: View {
        let option: AntwortOption
        let marke: AntwortMarke?
        var gewaehlt = false
        var symbol: String? = nil
        var darunter = false
        @ViewBuilder var zusatz: Zusatz

        private var farbe: Color? { marke?.richtig.map { $0 ? Color.matcha : Color.beni } }

        var body: some View {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    if let symbol { Image(systemName: symbol).foregroundStyle(gewaehlt ? Color.sumi : Color.sumiMittel).accessibilityHidden(true) }
                    Text(option.wert).font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(Color.sumiMittel)
                    Text(option.text).foregroundStyle(Color.sumi).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                    if !darunter { zusatz }
                    Markenzeichen(marke: marke)
                }
                if darunter { zusatz }
            }
            .padding(.horizontal, 12).padding(.vertical, 10)
            .frame(minHeight: SakuMass.tippflaeche)
            .background(farbe.map { $0.opacity(0.12) } ?? (gewaehlt ? Color.flaeche : Color.washiHell), in: RoundedRectangle(cornerRadius: SakuMass.radius))
            .overlay(RoundedRectangle(cornerRadius: SakuMass.radius).strokeBorder(farbe ?? (gewaehlt ? Color.sumi : Color.linie), lineWidth: 1))
            .contentShape(Rectangle())
        }
    }

    /// Menü, das wie ein Feld aussieht: zeigt die Wahl oder, dass hier zu wählen ist; „–“ nimmt sie zurück.
    struct Wahlfeld: View {
        /// Für VoiceOver: „Platz für 1“.
        let titel: String
        @Binding var wahl: String
        let leer: String
        var breit = false
        let optionen: [(wert: String, text: String)]

        var body: some View {
            let gewaehlt = optionen.first { $0.wert == wahl }?.text
            Menu {
                Picker(titel, selection: $wahl) {
                    Text("–").tag("")
                    ForEach(optionen, id: \.wert) { Text($0.text).tag($0.wert) }
                }
            } label: {
                HStack(spacing: 8) {
                    Text(gewaehlt ?? leer).monospacedDigit().foregroundStyle(gewaehlt == nil ? Color.sumiMittel : Color.sumi)
                        .multilineTextAlignment(.leading)
                    if breit { Spacer(minLength: 0) }
                    Image(systemName: "chevron.up.chevron.down").font(.footnote).foregroundStyle(Color.sumiMittel).accessibilityHidden(true)
                }
                .padding(.horizontal, 12)
                .frame(minHeight: SakuMass.tippflaeche)
                .background(Color.washi, in: RoundedRectangle(cornerRadius: SakuMass.radius))
                .overlay(RoundedRectangle(cornerRadius: SakuMass.radius).strokeBorder(Color.linie, lineWidth: 1))
                .contentShape(Rectangle())
            }
            .buttonStyle(.zeile)
            .accessibilityLabel(titel)
            .accessibilityValue(gewaehlt ?? "nichts gewählt")
        }
    }

    /// „✓“, „✕“ und was der Server dazuschreibt („Platz 2“, „Richtig: 28 Tage“).
    struct Markenzeichen: View {
        let marke: AntwortMarke?

        var body: some View {
            if let marke, marke.richtig != nil || marke.hinweis != nil {
                HStack(spacing: 6) {
                    if let hinweis = marke.hinweis { Text(hinweis).font(.footnote.weight(.semibold)) }
                    if let richtig = marke.richtig {
                        Image(systemName: richtig ? "checkmark.circle.fill" : "xmark.circle.fill")
                            .accessibilityLabel(richtig ? "richtig" : "falsch")
                    }
                }
                .foregroundStyle(marke.richtig.map { $0 ? Color.matcha : Color.beni } ?? Color.sumiMittel)
            }
        }
    }
}
