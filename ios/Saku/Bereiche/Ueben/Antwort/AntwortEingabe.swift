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
                Picker("Platz für \(option.wert)", selection: eintrag(\.position, option.wert)) {
                    Text("–").tag("")
                    ForEach(antwort.optionen.indices, id: \.self) { Text("\($0 + 1)").tag("\($0 + 1)") }
                }
                .pickerStyle(.menu).labelsHidden().frame(minHeight: SakuMass.tippflaeche)
            }
        }
    }

    @ViewBuilder private var zuordnung: some View {
        Text("Zuordnen").etikett()
        ForEach(antwort.optionen) { option in
            Optionszeile(option: option, marke: marke(option.wert), darunter: true) {
                Picker("Ziel für \(option.wert)", selection: eintrag(\.ziel, option.wert)) {
                    Text("–").tag("")
                    ForEach(antwort.ziele) { Text("\($0.wert) · \($0.text)").tag($0.wert) }
                }
                .pickerStyle(.menu).labelsHidden().frame(minHeight: SakuMass.tippflaeche)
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
        ScrollView(.horizontal) {
            Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 8) {
                ForEach(Array(antwort.zeilen.enumerated()), id: \.offset) { z, zeile in
                    GridRow {
                        ForEach(Array(zeile.enumerated()), id: \.offset) { s, vorgabe in
                            if z == 0 {
                                Text(vorgabe).etikett()
                            } else if vorgabe.isEmpty {
                                TextField("", text: zelle(z, s)).focused($fokus, equals: .zelle(z, s)).eingabefeld(fokus: fokus == .zelle(z, s))
                                    .frame(minWidth: 140)
                                    .accessibilityLabel("\(antwort.zeilen[0].indices.contains(s) ? antwort.zeilen[0][s] : "Spalte \(s + 1)"), Zeile \(z)")
                            } else {
                                Text(vorgabe)
                            }
                        }
                    }
                }
            }
            .padding(1)  // der Fokusring liegt auf dem Rand der Zellen
        }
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
            VStack(alignment: .leading, spacing: 4) {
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
