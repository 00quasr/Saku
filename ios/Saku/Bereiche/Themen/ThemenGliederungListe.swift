import SwiftUI

/// Die Gliederung statt des Wissensgraphen: ein Abschnitt je Prüfungsbereich, Themen mit aufklappbaren Unterthemen,
/// darunter die Lernfelder. Ein Tipp auf eine Zeile öffnet die Notiz.
struct ThemenGliederungListe: View {
    let gliederung: ThemenGliederung
    @Binding var auswahl: Notiz?
    /// Themen, deren Unterthemen zu sehen sind.
    @State private var offen: Set<Int> = []

    var body: some View {
        if gliederung.bereiche.isEmpty && gliederung.lernfelder.isEmpty {
            ContentUnavailableView("Noch ist der Garten leer", systemImage: "leaf",
                                   description: Text("Lege deine Prüfungen auf dem Server ab und starte die Analyse."))
        } else {
            List(selection: $auswahl) {
                ForEach(gliederung.bereiche) { bereich in
                    Section {
                        ForEach(bereich.kinder) { thema in
                            zeile(thema)
                            if offen.contains(thema.id) {
                                ForEach(thema.kinder) { unterthema in
                                    NavigationLink(value: Notiz.thema(unterthema.id)) { ThemaZeile(knoten: unterthema) }
                                        .padding(.leading, 28)
                                        .listRowBackground(flaeche(.thema(unterthema.id)))
                                }
                            }
                        }
                    } header: {
                        kopf(bereich)
                    }
                }
                if !gliederung.lernfelder.isEmpty {
                    Section {
                        ForEach(gliederung.lernfelder) { feld in
                            NavigationLink(value: Notiz.lernfeld(feld.id)) { NotizVerweisZeile(verweis: feld) }
                                .listRowBackground(flaeche(.lernfeld(feld.id)))
                        }
                    } header: {
                        Text("Lernfelder").etikett()
                    }
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
        }
    }

    /// Thema mit dem Knopf für seine Unterthemen. Der Knopf braucht einen eigenen Stil, sonst öffnete er wie die Zeile die Notiz.
    private func zeile(_ thema: ThemaKnoten) -> some View {
        HStack(spacing: 0) {
            // kein NavigationLink: der brächte seinen eigenen Pfeil neben den für die Unterthemen; die Auswahl der Liste öffnet die Notiz
            ThemaZeile(knoten: thema).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            if !thema.kinder.isEmpty {
                let auf = offen.contains(thema.id)
                Button {
                    withAnimation {
                        if auf { offen.remove(thema.id) } else { offen.insert(thema.id) }
                    }
                } label: {
                    Image(systemName: "chevron.down")
                        .rotationEffect(.degrees(auf ? 180 : 0))
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .foregroundStyle(Color.sumiMittel)
                .accessibilityLabel("Unterthemen von \(thema.name)")
                .accessibilityValue(auf ? "eingeblendet" : "ausgeblendet")
            }
        }
        .tag(Notiz.thema(thema.id))
        .listRowBackground(flaeche(.thema(thema.id)))
    }

    /// Eigene Flächen überdecken die Markierung der Liste: die offene Notiz bleibt deshalb über die Fläche erkennbar.
    private func flaeche(_ notiz: Notiz) -> Color {
        auswahl == notiz ? Color.linie : Color.washiHell
    }

    private func kopf(_ bereich: ThemaKnoten) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(bereich.name).etikett()
            HStack(spacing: 6) {
                Text(bereich.stufeZeichen).font(.system(.footnote, design: .serif)).accessibilityHidden(true)
                Text("\(bereich.stufeWort) · \(bereich.lernstand)")
            }
            .font(.footnote)
            .foregroundStyle(Color.sumiMittel)
            .textCase(nil)
        }
        .padding(.bottom, 4)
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
                .font(.system(.title3, design: .serif))
                .foregroundStyle(Color.sumi)
                .scaleEffect(gross ? 1.4 : 1)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(knoten.name).foregroundStyle(Color.sumi)
                Text("\(knoten.stufeWort) · \(knoten.lernstand)")
                    .font(.footnote).monospacedDigit().foregroundStyle(Color.sumiMittel)
                Text(knoten.gewicht)
                    .font(.footnote).monospacedDigit().foregroundStyle(Color.sumiMittel)
            }
        }
        .padding(.vertical, 2)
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
            if let untertitel = verweis.untertitel {
                Text(untertitel).font(.footnote).monospacedDigit().foregroundStyle(Color.sumiMittel)
            }
        }
        .padding(.vertical, 2)
    }
}
