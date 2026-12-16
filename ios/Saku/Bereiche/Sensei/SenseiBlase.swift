import SwiftUI

/// „先生 Sensei · Tipp“ in Indigo. Das Kanji steht nie allein und wird nicht vorgelesen.
struct SenseiEtikett: View {
    var titel: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text("先生").font(.mincho(13, relativeTo: .caption2)).accessibilityHidden(true)
            Text(titel.map { "Sensei · \($0)" } ?? "Sensei").font(.etikett).textCase(.uppercase).tracking(1.3)
        }
        .foregroundStyle(Color.ai)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

extension View {
    /// Was Sensei sagt, steht an einer 2 pt feinen Linie in Indigo (docs/DESIGN.md).
    func senseiLinie() -> some View {
        padding(.leading, SakuMass.rand)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .leading) { Color.ai.frame(width: 2) }
    }
}

/// Was Sensei sagt, mit der Linie in Indigo links: solange er schreibt der Text, wie er kommt, am Ende das Dokument mit
/// Tabellen, Code und Quellen, die in den Bereich Üben führen.
struct SenseiAntwortAnsicht: View {
    let antwort: SenseiAntwort
    /// Nur an der Karte in Üben: den Vorschlag von „Prüfen“ als Bewertung übernehmen.
    var uebernehmen: ((SenseiBewertung) -> Void)?
    /// „Tipp“, „Erklären“ hinter dem Etikett; im Gespräch wiederholte der Titel nur den Namen der Seite.
    var mitTitel = true
    /// Das Dokument kennt seine Höhe (die InhaltAnsicht beginnt mit 1 pt).
    @State private var gesetzt = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SenseiEtikett(titel: mitTitel ? antwort.kopf?.titel : nil)
            if let kennzeichen = antwort.kopf?.kennzeichen {
                Text(kennzeichen).font(.footnote.weight(.medium)).foregroundStyle(Color.sumi)
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .overlay(RoundedRectangle(cornerRadius: SakuMass.radius).strokeBorder(Color.linie, lineWidth: 1))
            }
            if let hinweis = antwort.kopf?.hinweis { Text(hinweis).kleinGedaempft() }
            if let html = antwort.html, !html.isEmpty {
                // bis das Dokument gesetzt ist, bleibt der geschriebene Text stehen: sonst fiele die Antwort kurz in sich zusammen
                ZStack(alignment: .topLeading) {
                    if !gesetzt, !antwort.text.isEmpty { geschrieben }
                    InhaltAnsicht(html: html)
                        .onGeometryChange(for: Bool.self) { $0.size.height > 8 } action: { gesetzt = $0 }
                        .opacity(gesetzt ? 1 : 0)
                }
            } else if !antwort.text.isEmpty {
                geschrieben.accessibilityAddTraits(antwort.laeuft ? .updatesFrequently : [])
            }
            if let bewertung = antwort.kopf?.bewertung { SenseiBewertungAnsicht(bewertung: bewertung, uebernehmen: uebernehmen) }
            if let meldung = antwort.meldung { Text(meldung).kleinGedaempft() }
            if antwort.laeuft {
                HStack(spacing: 12) {
                    ProgressView().tint(Color.ai)
                    Button("Abbrechen") { antwort.abbrechen() }.buttonStyle(.verweis).font(.footnote)
                }
            }
        }
        .senseiLinie()
        .onChange(of: antwort.html) { gesetzt = false }  // eine neue Frage an derselben Stelle: wieder von vorn
    }

    /// Fett, kursiv und Code schon beim Schreiben gesetzt; Überschriften, Listen und Tabellen setzt erst das Dokument.
    private var geschrieben: some View {
        Text((try? AttributedString(markdown: antwort.text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
             ?? AttributedString(antwort.text))
            .foregroundStyle(Color.sumi).textSelection(.enabled)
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
                Text(bewertung.note).kleinGedaempft()
            }
            .accessibilityElement(children: .combine)
            liste("Richtig", bewertung.richtig, zeichen: "✓", farbe: .matcha)
            liste("Fehlt", bewertung.fehlt, zeichen: "–", farbe: .beni)
            Text(bewertung.hinweis).font(.subheadline).foregroundStyle(Color.sumi)
            Text(bewertung.vorschlagText).font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(Color.sumi)
            if let uebernehmen {
                Button { uebernehmen(bewertung) } label: { Text("Übernehmen").frame(maxWidth: .infinity) }
                    .buttonStyle(SakuKnopf(gefuellt: true)).frame(maxWidth: 420)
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
