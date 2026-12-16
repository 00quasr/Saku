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
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                if let ergebnis = auswertung.ergebnis { self.ergebnis(ergebnis) }
                if let erklaerung = auswertung.erklaerung { Text(erklaerung) }
                VStack(spacing: 0) {
                    ForEach(Array(auswertung.teilaufgaben.enumerated()), id: \.offset) { nummer, zeile in
                        Button { seite = nummer } label: { self.zeile(zeile) }.buttonStyle(.plain)
                        if nummer < auswertung.teilaufgaben.count - 1 { Divider().overlay(Color.linie) }
                    }
                }
                .padding(.horizontal, 16)
                .background(Color.washiHell, in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.linie, lineWidth: 1))
                if !auswertung.fertig { auswerten }
            }
            .padding(16)
            .frame(maxWidth: 760, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
    }

    private func ergebnis(_ ergebnis: Pruefung.Auswertung.Ergebnis) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 20) {
                PruefungHanko(bestanden: ergebnis.bestanden)
                VStack(alignment: .leading, spacing: 8) {
                    // der Stempel steht nie allein: daneben der deutsche Satz
                    Text(ergebnis.satz).font(.ueberschrift).accessibilityAddTraits(.isHeader)
                    Text(ergebnis.punkte).font(.footnote).monospacedDigit().foregroundStyle(Color.sumiMittel)
                }
            }
            Button { schliessen() } label: { Text("Zur Übersicht").frame(maxWidth: .infinity) }
                .buttonStyle(SakuKnopf(gefuellt: true))
            if let fehlerkorb = ergebnis.fehlerkorb {
                Button { wegweiser.oeffne(fehlerkorb) } label: { Text("Fehlerkorb üben").frame(maxWidth: .infinity) }
                    .buttonStyle(SakuKnopf())
            }
            Text(ergebnis.hinweis).font(.footnote).foregroundStyle(Color.sumiMittel)
        }
        .karte()
    }

    private func zeile(_ zeile: Pruefung.Auswertung.Zeile) -> some View {
        let eingetragen = (lauf.punkte[zeile.id] ?? "").trimmingCharacters(in: .whitespaces)
        return HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(zeile.teilaufgabe.kennung).font(.body.weight(.medium)).foregroundStyle(Color.sumi).multilineTextAlignment(.leading)
                if let dazu = zeile.bewertet ?? zeile.auto?.text {
                    Text(dazu).font(.footnote).foregroundStyle(Color.sumiMittel).multilineTextAlignment(.leading)
                }
            }
            Spacer(minLength: 0)
            // nach dem Auswerten „4 von 8“, davor was eingetragen ist
            Text(zeile.erreicht ?? (eingetragen.isEmpty ? "Punkte fehlen" : "\(eingetragen) \(zeile.von)"))
                .font(.subheadline).monospacedDigit()
                .foregroundStyle(zeile.erreicht == nil && eingetragen.isEmpty ? Color.sumiMittel : Color.sumi)
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Color.sumiMittel).accessibilityHidden(true)
        }
        .padding(.vertical, 12)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }

    private var auswerten: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let fehler = lauf.fehler {
                Label(fehler, systemImage: "exclamationmark.circle").font(.subheadline).foregroundStyle(Color.beni)
            }
            Button { Task { await lauf.auswerten() } } label: {
                Group { if lauf.laeuft { ProgressView() } else { Text("Auswerten") } }.frame(maxWidth: .infinity)
            }
            .buttonStyle(SakuKnopf(gefuellt: true))
            .controlSize(.large)
            .disabled(lauf.laeuft || lauf.ohnePunkte > 0)
            Text(lauf.ohnePunkte == 0 ? "Danach stehen Note und Stempel fest, die Punkte lassen sich nicht mehr ändern."
                 : lauf.ohnePunkte == 1 ? "Bei einer Teilaufgabe fehlen noch die Punkte. Trag auch 0 ein."
                 : "Bei \(lauf.ohnePunkte) Teilaufgaben fehlen noch die Punkte. Trag auch 0 ein.")
                .font(.footnote).foregroundStyle(Color.sumiMittel)
        }
    }

    // MARK: Teilaufgabe

    private func teilaufgabe(_ zeile: Pruefung.Auswertung.Zeile, nummer: Int) -> some View {
        let t = zeile.teilaufgabe
        return ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text([t.kennung, t.punkteText].compactMap { $0 }.joined(separator: " · ")).font(.subheadline.weight(.medium))
                    .accessibilityAddTraits(.isHeader)
                TeilaufgabeAnsicht(teilaufgabe: t)
                VStack(alignment: .leading, spacing: 8) {
                    Text("Deine Antwort").etikett()
                    if let marken = zeile.marken {
                        AntwortEingabe(antwort: t.antwort, wert: .constant(zeile.eingabe.wert), marken: marken)
                    } else if let eigene = zeile.eigene {
                        Text(eigene).font([.code, .sql, .tabelle].contains(t.antwort.art) ? .code : .body).textSelection(.enabled).karte()
                    } else {
                        Text("Keine Antwort").foregroundStyle(Color.sumiMittel)
                    }
                }
                if let loesung = zeile.loesungHtml {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Lösungshinweis").etikett()
                        InhaltAnsicht(html: loesung)
                    }
                }
                punkte(zeile)
            }
            .padding(16)
            .frame(maxWidth: 760, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .id(nummer)  // jede Teilaufgabe beginnt oben
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            // vor der ersten und nach der letzten liegt die Übersicht: dort wird ausgewertet
            PruefungBlaettern(titel: "\(nummer + 1) von \(auswertung.teilaufgaben.count)") {
                seite = nummer > 0 ? nummer - 1 : nil
            } weiter: {
                seite = nummer + 1 < auswertung.teilaufgaben.count ? nummer + 1 : nil
            } uebersicht: {
                seite = nil
            }
        }
        .toolbar {
            // nur, solange hier getippt wird: sonst stünde der Knopf auch über fremden Feldern
            ToolbarItemGroup(placement: .keyboard) {
                if tippt {
                    Spacer()
                    Button("Fertig") { tippt = false }
                }
            }
        }
    }

    @ViewBuilder private func punkte(_ zeile: Pruefung.Auswertung.Zeile) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Punkte").etikett()
            if let erreicht = zeile.erreicht {
                Text(erreicht).font(.title3.weight(.semibold)).monospacedDigit()
                if let bewertet = zeile.bewertet { Text(bewertet).font(.footnote).foregroundStyle(Color.sumiMittel) }
            } else {
                HStack(spacing: 12) {
                    // als Text, wie eingetippt („2,5“): der Server liest und begrenzt die Punkte
                    TextField("–", text: Binding(get: { lauf.punkte[zeile.id] ?? "" }, set: { lauf.punkte[zeile.id] = $0 }))
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .monospacedDigit()
                        .focused($tippt)
                        .padding(.horizontal, 12)
                        .frame(width: feldbreite)
                        .frame(minHeight: 44)
                        .background(Color.washiHell, in: RoundedRectangle(cornerRadius: 6))
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.linie, lineWidth: 1))
                        .accessibilityLabel("Punkte, \(zeile.von)")
                    Text(zeile.von).monospacedDigit().foregroundStyle(Color.sumiMittel)
                }
                if let auto = zeile.auto {
                    Label(auto.text, systemImage: auto.fehler ? "xmark.circle" : "checkmark.circle").font(.footnote)
                        .foregroundStyle(auto.fehler ? Color.beni : Color.sumiMittel)
                }
                if let stichpunkte = zeile.stichpunkteHtml { InhaltAnsicht(html: stichpunkte) }
            }
        }
    }
}

/// Hanko-Stempel auf dem Ergebnis: 合格 in Zinnoberrot bei bestanden, sonst 再 in Grau; senkrecht gesetzt, leicht gedreht und
/// einmal aufgedrückt (docs/DESIGN.md). Daneben gehört immer der deutsche Satz.
struct PruefungHanko: View {
    let bestanden: Bool
    @Environment(\.accessibilityReduceMotion) private var ohneBewegung
    @ScaledMetric(relativeTo: .largeTitle) private var groesse: CGFloat = 36
    @State private var gestempelt = false

    var body: some View {
        let farbe = bestanden ? Color.shu : Color.sumiMittel
        VStack(spacing: groesse * 0.15) {
            ForEach(Array(bestanden ? "合格" : "再"), id: \.self) { Text(String($0)) }
        }
        .font(.system(size: groesse, weight: .bold, design: .serif))
        .foregroundStyle(farbe)
        .padding(.vertical, groesse * 0.3)
        .padding(.horizontal, groesse * 0.2)
        .overlay(RoundedRectangle(cornerRadius: groesse * 0.18).stroke(farbe, lineWidth: 3))
        .rotationEffect(.degrees(gestempelt ? -6 : -14))
        .scaleEffect(gestempelt ? 1 : 1.6)
        .opacity(gestempelt ? 1 : 0)
        .padding(6)  // Platz für die Drehung
        .onAppear {
            withAnimation(ohneBewegung ? nil : .spring(duration: 0.35, bounce: 0.3)) { gestempelt = true }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(bestanden ? "Bestanden" : "Noch einmal")
        .accessibilityAddTraits(.isImage)
    }
}
