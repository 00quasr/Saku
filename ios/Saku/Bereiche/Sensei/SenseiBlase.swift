import SwiftUI

/// „先生 Sensei · Tipp“ in Indigo. Das Kanji steht nie allein und wird nicht vorgelesen.
struct SenseiEtikett: View {
    var titel: String?

    var body: some View {
        HStack(spacing: 4) {
            Text("先生").accessibilityHidden(true)
            Text(titel.map { "Sensei · \($0)" } ?? "Sensei")
        }
        .font(.etikett)
        .textCase(.uppercase)
        .tracking(1.3)
        .foregroundStyle(Color.ai)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// Was Sensei sagt, mit der Linie in Indigo links (docs/DESIGN.md): solange er schreibt der Text, wie er kommt, am Ende
/// das Dokument mit Tabellen, Code und Quellen, die in den Bereich Üben führen.
struct SenseiAntwortAnsicht: View {
    let antwort: SenseiAntwort
    /// Nur an der Karte in Üben: den Vorschlag von „Prüfen“ als Bewertung übernehmen.
    var uebernehmen: ((SenseiBewertung) -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SenseiEtikett(titel: antwort.kopf?.titel)
            if let kennzeichen = antwort.kopf?.kennzeichen {
                Text(kennzeichen).font(.footnote.weight(.medium)).foregroundStyle(Color.sumi)
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.linie, lineWidth: 1))
            }
            if let hinweis = antwort.kopf?.hinweis { Text(hinweis).font(.footnote).foregroundStyle(Color.sumiMittel) }
            if let html = antwort.html, !html.isEmpty {
                InhaltAnsicht(html: html)
            } else if !antwort.text.isEmpty {
                Text(geschrieben).foregroundStyle(Color.sumi).textSelection(.enabled)
                    .accessibilityAddTraits(antwort.laeuft ? .updatesFrequently : [])
            }
            if let bewertung = antwort.kopf?.bewertung { SenseiBewertungAnsicht(bewertung: bewertung, uebernehmen: uebernehmen) }
            if let meldung = antwort.meldung { Text(meldung).font(.footnote).foregroundStyle(Color.sumiMittel) }
            if antwort.laeuft {
                HStack(spacing: 12) {
                    ProgressView()
                    Button("Abbrechen") { antwort.abbrechen() }.frame(minHeight: 44)
                }
            }
        }
        .padding(.leading, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .leading) { Rectangle().fill(Color.ai).frame(width: 2) }
    }

    /// Fett, kursiv und Code schon beim Schreiben gesetzt; Überschriften, Listen und Tabellen setzt erst das Dokument.
    private var geschrieben: AttributedString {
        (try? AttributedString(markdown: antwort.text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(antwort.text)
    }
}

/// „Antwort prüfen“: geschätzte Punkte, was richtig ist und was fehlt, und der Vorschlag für die Bewertung.
struct SenseiBewertungAnsicht: View {
    let bewertung: SenseiBewertung
    var uebernehmen: ((SenseiBewertung) -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(bewertung.punkteText).font(.ueberschrift).monospacedDigit().foregroundStyle(Color.sumi)
                Text(bewertung.note).font(.footnote).foregroundStyle(Color.sumiMittel)
            }
            .accessibilityElement(children: .combine)
            liste("Richtig", bewertung.richtig, zeichen: "✓", farbe: .matcha)
            liste("Fehlt", bewertung.fehlt, zeichen: "–", farbe: .beni)
            Text(bewertung.hinweis).foregroundStyle(Color.sumi)
            Text(bewertung.vorschlagText).font(.subheadline.weight(.semibold)).foregroundStyle(Color.sumi)
            if let uebernehmen {
                Button("Übernehmen") { uebernehmen(bewertung) }.buttonStyle(SakuKnopf(gefuellt: true))
            }
        }
    }

    @ViewBuilder private func liste(_ titel: String, _ punkte: [String], zeichen: String, farbe: Color) -> some View {
        if !punkte.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Text(titel).etikett()
                ForEach(Array(punkte.enumerated()), id: \.offset) { _, punkt in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(zeichen).fontWeight(.semibold).foregroundStyle(farbe).frame(width: 16).accessibilityHidden(true)
                        Text(punkt).foregroundStyle(Color.sumi)
                    }
                    .font(.subheadline)
                }
            }
        }
    }
}
