import SwiftUI

/// Auswertung einer abgegebenen Simulation: je Teilaufgabe die eigene Antwort, der Lösungshinweis und die Punkte dazu (was
/// Saku selbst prüft, ist vorbelegt). Nach dem Auswerten stehen oben Note und Stempel; ausgewertet wird nur einmal.
struct PruefungAuswertung: View {
    let lauf: PruefungLauf
    let auswertung: Pruefung.Auswertung
    /// nil: die Übersicht mit Ergebnis und allen Teilaufgaben, sonst die Teilaufgabe an dieser Stelle.
    @State private var seite: Int?
    @FocusState private var tippt: Bool
    @ScaledMetric private var feldbreite: CGFloat = 96
    @Environment(Wegweiser.self) private var wegweiser
    @Environment(\.dismiss) private var schliessen

    var body: some View {
        Group {
            if let seite, auswertung.teilaufgaben.indices.contains(seite) {
                teilaufgabe(auswertung.teilaufgaben[seite], nummer: seite)
            } else {
                uebersicht
            }
        }
        // frisch ausgewertet: Stempel und Note stehen auf der Übersicht
        .onChange(of: auswertung.fertig) { seite = nil }
    }

    // MARK: Übersicht

    private var uebersicht: some View {
        SakuSeite(titel: lauf.stand.bereich) {
            SakuKopf(bild: auswertung.ergebnis?.bestanden == true ? "mankai" : "shiken", kanji: "試", wort: "Auswertung", titel: lauf.stand.bereich, schmal: true)
            if let ergebnis = auswertung.ergebnis { self.ergebnis(ergebnis).transition(.tusche) }
            if let erklaerung = auswertung.erklaerung { Text(erklaerung).font(.subheadline) }
            SakuAbschnitt("Teilaufgaben", zusatz: auswertung.fertig || lauf.ohnePunkte == 0 ? nil : "\(lauf.ohnePunkte) ohne Punkte") {
                SakuGruppe {
                    ForEach(Array(auswertung.teilaufgaben.enumerated()), id: \.offset) { nummer, zeile in
                        Button { seite = nummer } label: { self.zeile(zeile) }.buttonStyle(.zeile)
                    }
                }
            }
            .padding(.top, 8)
            if !auswertung.fertig { auswerten }
        }
    }

    private func ergebnis(_ ergebnis: Pruefung.Auswertung.Ergebnis) -> some View {
        VStack(alignment: .leading, spacing: SakuMass.rand) {
            HStack(alignment: .top, spacing: SakuMass.rand) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Ergebnis").etikett()
                    // der Stempel steht nie allein: daneben der deutsche Satz
                    Text(ergebnis.satz).font(.ueberschrift).accessibilityAddTraits(.isHeader)
                    Text(ergebnis.punkte).kleinGedaempft()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                SakuStempel(bestanden: ergebnis.bestanden)
            }
            Text(ergebnis.hinweis).kleinGedaempft()
            if let fehlerkorb = ergebnis.fehlerkorb {
                Button { wegweiser.oeffne(fehlerkorb) } label: { Text("Fehlerkorb üben").frame(maxWidth: .infinity) }
                    .buttonStyle(SakuKnopf(gefuellt: true))
            }
            Button { schliessen() } label: { Text("Zur Übersicht").frame(maxWidth: .infinity) }
                .buttonStyle(SakuKnopf(gefuellt: ergebnis.fehlerkorb == nil))
        }
        .karte()
    }

    private func zeile(_ zeile: Pruefung.Auswertung.Zeile) -> some View {
        let eingetragen = (lauf.punkte[zeile.id] ?? "").trimmingCharacters(in: .whitespaces)
        let fehlt = zeile.erreicht == nil && eingetragen.isEmpty
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(zeile.teilaufgabe.kennung).foregroundStyle(Color.sumi)
                if let dazu = zeile.bewertet ?? zeile.auto?.text { Text(dazu).kleinGedaempft() }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 8)
            // nach dem Auswerten „4 von 8“, davor was eingetragen ist
            Text(zeile.erreicht ?? (fehlt ? "Punkte fehlen" : "\(eingetragen) \(zeile.von)"))
                .font(.subheadline).monospacedDigit()
                .foregroundStyle(fehlt ? Color.sumiMittel : Color.sumi)
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Color.sumiMittel).accessibilityHidden(true)
        }
        .zeile()
        .contentShape(Rectangle())
    }

    private var auswerten: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let fehler = lauf.fehler { SakuHinweis(fehler, art: .fehler) }
            Button { Task { await lauf.auswerten() } } label: {
                Group { if lauf.laeuft { ProgressView().tint(Color.sumiMittel) } else { Text("Auswerten") } }.frame(maxWidth: .infinity)
            }
            .buttonStyle(SakuKnopf(gefuellt: true))
            .disabled(lauf.laeuft || lauf.ohnePunkte > 0)
            Text(lauf.ohnePunkte == 0 ? "Danach stehen Note und Stempel fest, die Punkte lassen sich nicht mehr ändern."
                 : lauf.ohnePunkte == 1 ? "Bei einer Teilaufgabe fehlen noch die Punkte. Trag auch 0 ein."
                 : "Bei \(lauf.ohnePunkte) Teilaufgaben fehlen noch die Punkte. Trag auch 0 ein.")
                .kleinGedaempft()
        }
    }

    // MARK: Teilaufgabe

    private func teilaufgabe(_ zeile: Pruefung.Auswertung.Zeile, nummer: Int) -> some View {
        let t = zeile.teilaufgabe
        return SakuSeite(titel: lauf.stand.bereich) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Teilaufgabe \(nummer + 1) von \(auswertung.teilaufgaben.count)").etikett()
                Text(t.kennung).font(.ueberschrift).accessibilityAddTraits(.isHeader)
                if let punkte = t.punkteText { Text(punkte).kleinGedaempft() }
            }
            .padding(.top, 8)
            TeilaufgabeAnsicht(teilaufgabe: t)
            SakuAbschnitt("Deine Antwort") {
                if let marken = zeile.marken {
                    AntwortEingabe(antwort: t.antwort, wert: .constant(zeile.eingabe.wert), marken: marken)
                } else if let eigene = zeile.eigene {
                    Text(eigene).font([.code, .sql, .tabelle].contains(t.antwort.art) ? .code : .body).textSelection(.enabled).karte()
                } else {
                    Text("Keine Antwort").foregroundStyle(Color.sumiMittel)
                }
            }
            if let loesung = zeile.loesungHtml {
                SakuAbschnitt("Lösungshinweis") { InhaltAnsicht(html: loesung) }
            }
            punkte(zeile)
        }
        .id(nummer)  // jede Teilaufgabe beginnt oben
        .scrollDismissesKeyboard(.interactively)
        .zurueckZurUebersicht { seite = nil }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            // vor der ersten und nach der letzten liegt die Übersicht: dort wird ausgewertet
            SakuBlaettern(titel: "\(nummer + 1) von \(auswertung.teilaufgaben.count)") {
                seite = nummer > 0 ? nummer - 1 : nil
            } weiter: {
                seite = nummer + 1 < auswertung.teilaufgaben.count ? nummer + 1 : nil
            } uebersicht: {
                seite = nil
            }
        }
    }

    private func punkte(_ zeile: Pruefung.Auswertung.Zeile) -> some View {
        ScrollViewReader { leser in
            punktekarte(zeile)
                // iOS rückt nur die Schreibmarke über die Leiste: das Feld soll mit seinem Rand frei stehen
                .onChange(of: tippt) { if tippt { bewegt { leser.scrollTo("punktefeld", anchor: .center) } } }
        }
    }

    private func punktekarte(_ zeile: Pruefung.Auswertung.Zeile) -> some View {
        SakuAbschnitt("Punkte") {
            if let erreicht = zeile.erreicht {
                Text(erreicht).font(.system(.title2, weight: .light)).monospacedDigit()
                if let bewertet = zeile.bewertet { Text(bewertet).kleinGedaempft() }
            } else {
                HStack(spacing: 12) {
                    // als Text, wie eingetippt („2,5“): der Server liest und begrenzt die Punkte
                    TextField("–", text: Binding(get: { lauf.punkte[zeile.id] ?? "" }, set: { lauf.punkte[zeile.id] = $0 }))
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .monospacedDigit()
                        .focused($tippt)
                        .frame(width: feldbreite - 24)
                        .pruefungFeld(fokus: tippt)
                        .accessibilityLabel("Punkte, \(zeile.von)")
                    Text(zeile.von).monospacedDigit().foregroundStyle(Color.sumiMittel)
                }
                .id("punktefeld")
                if let auto = zeile.auto { SakuHinweis(auto.text, art: auto.fehler ? .fehler : .hinweis) }
                if let stichpunkte = zeile.stichpunkteHtml { InhaltAnsicht(html: stichpunkte) }
            }
        }
        .karte()
    }
}
