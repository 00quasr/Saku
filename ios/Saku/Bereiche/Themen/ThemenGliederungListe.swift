import SwiftUI

/// Die Gliederung statt des Wissensgraphen: ein Abschnitt je Prüfungsbereich, Themen mit aufklappbaren Unterthemen,
/// darunter die Lernfelder. Ein Tipp auf eine Zeile öffnet die Notiz.
struct ThemenGliederungListe: View {
    let gliederung: ThemenGliederung
    @Binding var auswahl: Notiz?
    /// Breit steht die Notiz neben der Gliederung: ihre Zeile bleibt über die Fläche erkennbar, und die Spalte trägt
    /// keinen Titel, weil die Leiste der Bereiche über ihr schwebt.
    var daneben = false
    /// Themen, deren Unterthemen zu sehen sind.
    @State private var offen: Set<Int> = []

    var body: some View {
        if gliederung.bereiche.isEmpty && gliederung.lernfelder.isEmpty {
            SakuLeer("Noch ist der Garten leer.", text: "Lege deine Prüfungen auf dem Server ab und starte die Analyse.", kanji: "庭")
        } else {
            SakuSeite(titel: daneben ? nil : "Themen") {
                SakuKopf(bild: "niwa", kanji: "庭", wort: "Themen", titel: "Dein Garten", schmal: true)
                ForEach(gliederung.bereiche) { bereich in
                    SakuAbschnitt(bereich.name, zusatz: "\(bereich.stufeWort) · \(bereich.lernstand)") {
                        SakuGruppe {
                            ForEach(bereich.kinder) { thema in
                                zeile(thema)
                                if offen.contains(thema.id) {
                                    ForEach(thema.kinder) { unterthema in
                                        verweis(.thema(unterthema.id)) { ThemaZeile(knoten: unterthema).padding(.leading, 32) }
                                            .transition(.opacity)
                                    }
                                }
                            }
                        }
                    }
                    .padding(.top, 8)
                }
                if !gliederung.lernfelder.isEmpty {
                    SakuAbschnitt("Lernfelder") {
                        SakuGruppe {
                            ForEach(gliederung.lernfelder) { feld in
                                verweis(.lernfeld(feld.id)) { NotizVerweisZeile(verweis: feld) }
                            }
                        }
                    }
                    .padding(.top, 8)
                }
            }
        }
    }

    /// Thema mit dem Knopf für seine Unterthemen: die Zeile öffnet die Notiz, der Pfeil klappt auf.
    private func zeile(_ thema: ThemaKnoten) -> some View {
        HStack(spacing: 0) {
            verweis(.thema(thema.id), pfeil: thema.kinder.isEmpty) { ThemaZeile(knoten: thema) }
            if !thema.kinder.isEmpty {
                let auf = offen.contains(thema.id)
                Button {
                    bewegt {
                        if auf { offen.remove(thema.id) } else { offen.insert(thema.id) }
                    }
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color.sumiMittel)
                        .rotationEffect(.degrees(auf ? 180 : 0))
                        .frame(minWidth: 48, minHeight: SakuMass.tippflaeche)
                        .frame(maxHeight: .infinity)
                }
                .buttonStyle(.zeile)
                .accessibilityLabel("Unterthemen von \(thema.name)")
                .accessibilityValue(auf ? "eingeblendet" : "ausgeblendet")
            }
        }
        .background(offenDaneben(.thema(thema.id)) ? Color.flaeche : Color.clear)
    }

    private func offenDaneben(_ notiz: Notiz) -> Bool {
        daneben && auswahl == notiz
    }

    /// Zeile, die eine Notiz öffnet.
    private func verweis(_ notiz: Notiz, pfeil: Bool = true, @ViewBuilder inhalt: () -> some View) -> some View {
        Button { auswahl = notiz } label: {
            HStack(spacing: 12) {
                inhalt().frame(maxWidth: .infinity, alignment: .leading)
                if pfeil {
                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Color.sumiMittel).accessibilityHidden(true)
                }
            }
            .zeile()
        }
        .buttonStyle(.zeile)
        .background(offenDaneben(notiz) && pfeil ? Color.flaeche : Color.clear)
        .accessibilityAddTraits(offenDaneben(notiz) ? .isSelected : [])
    }
}

/// Zeile eines Themas: Wachstumsstufe als Zeichen und Wort, Lernstand und Gewicht in der Prüfung.
struct ThemaZeile: View {
    let knoten: ThemaKnoten
    @Environment(\.accessibilityReduceMotion) private var ruhig
    @State private var gross = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(knoten.stufeZeichen)
                .font(.mincho(20, relativeTo: .title3))
                .foregroundStyle(Color.sumi)
                .scaleEffect(gross ? 1.4 : 1)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(knoten.name).foregroundStyle(Color.sumi)
                Text("\(knoten.stufeWort) · \(knoten.lernstand)").kleinGedaempft()
                Text(knoten.gewicht).kleinGedaempft()
            }
            .multilineTextAlignment(.leading)
        }
        .accessibilityElement(children: .combine)
        .task {
            // Der Garten blüht: eine Stufe aufgestiegen, das Zeichen pulsiert einmal sanft
            guard knoten.aufgeblueht, !ruhig else { return }
            withAnimation(.easeInOut(duration: 0.6)) { gross = true }
            try? await Task.sleep(for: .milliseconds(600))
            withAnimation(.easeInOut(duration: 0.6)) { gross = false }
        }
    }
}

/// Zeile eines Verweises mit Untertitel (Lernfeld in der Gliederung, Thema eines Lernfelds).
struct NotizVerweisZeile: View {
    let verweis: NotizVerweis

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verweis.name).foregroundStyle(Color.sumi)
            if let untertitel = verweis.untertitel { Text(untertitel).kleinGedaempft() }
        }
        .multilineTextAlignment(.leading)
    }
}
