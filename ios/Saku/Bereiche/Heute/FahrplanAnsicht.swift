import SwiftUI

/// Fahrplan bis zur Prüfung: Prognose der nächsten Tage, Tempo, Abdeckung nach Prüfungsgewicht, was am meisten bringt
/// und die Meilensteine. Liegt im NavigationStack von Heute.
struct FahrplanAnsicht: View {
    @Environment(Sitzung.self) private var sitzung
    @Environment(Wegweiser.self) private var wegweiser
    @State private var spanne = 14

    var body: some View {
        Laden(kennung: spanne) {
            try await sitzung.hole("fahrplan", ["tage": String(spanne)]) as Fahrplan
        } inhalt: { fahrplan in
            if fahrplan.leer {
                HeuteLeerHinweis()
            } else {
                ScrollView {
                    VStack(spacing: 16) {
                        kopf(fahrplan)
                        prognose(fahrplan)
                        tempo(fahrplan.tempo)
                        abdeckung(fahrplan.abdeckung)
                        gewinn(fahrplan.gewinn)
                        if !fahrplan.meilensteine.isEmpty { meilensteine(fahrplan.meilensteine) }
                    }
                    .frame(maxWidth: 760)
                    .padding(16)
                    .frame(maxWidth: .infinity)
                }
                .foregroundStyle(Color.sumi)
            }
        }
        .background(Color.washi)
        .navigationTitle("Fahrplan")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func kopf(_ fahrplan: Fahrplan) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HeuteEtikett(kanji: "日程", text: "Fahrplan")
            Text(fahrplan.titel).font(.titel)
            if let hinweis = fahrplan.hinweis {
                Text(hinweis)
                Button("Termin eintragen") { wegweiser.oeffne("/einstellungen") }.buttonStyle(SakuKnopf())
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 132), alignment: .topLeading)], alignment: .leading, spacing: 12) {
                    ForEach(fahrplan.kennzahlen, id: \.etikett) { kennzahl in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(kennzahl.etikett).etikett()
                            Text(kennzahl.zahl).font(.largeTitle.weight(.light)).monospacedDigit()
                            Text(kennzahl.text).kleinGedaempft()
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func prognose(_ fahrplan: Fahrplan) -> some View {
        let hoechst = CGFloat(max(fahrplan.prognose.map { $0.wdh + $0.neu }.max() ?? 1, 1))
        let saeulen = HStack(alignment: .bottom, spacing: 2) {
            ForEach(fahrplan.prognose) { tag in
                VStack(spacing: 2) {
                    Group {
                        if tag.pruefung {
                            Image(systemName: "flag.fill").foregroundStyle(Color.shu)
                        } else {
                            Text(tag.wdh + tag.neu > 0 ? "\(tag.wdh + tag.neu)" : " ").monospacedDigit()
                        }
                    }
                    .font(.caption2)
                    VStack(spacing: 0) {
                        Spacer(minLength: 0)
                        // heute in Zinnoberrot; neue heller als Wiederholungen, wie in der Legende
                        (tag.heute ? Color.shu : Color.sumi).opacity(0.35).frame(height: 96 * CGFloat(tag.neu) / hoechst)
                        (tag.heute ? Color.shu : Color.sumi).opacity(0.8).frame(height: 96 * CGFloat(tag.wdh) / hoechst)
                    }
                    .frame(height: 96)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
                    Text("\(tag.buchstabe)\n\(tag.nummer)").font(.caption2).monospacedDigit().multilineTextAlignment(.center)
                }
                .foregroundStyle(tag.heute || tag.pruefung ? Color.shu : Color.sumiMittel)
                .frame(minWidth: 18, maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(tag.text)
            }
        }
        return VStack(alignment: .leading, spacing: 12) {
            Text("Wiederholungen · nächste \(fahrplan.spanne) Tage").etikett()
            Picker("Zeitraum", selection: $spanne) {
                Text("14 Tage").tag(14)
                Text("30 Tage").tag(30)
            }
            .pickerStyle(.segmented)
            // 30 Säulen passen auf dem iPhone nicht nebeneinander: dann seitlich schieben
            ViewThatFits(in: .horizontal) {
                saeulen
                ScrollView(.horizontal) { saeulen }
            }
            HStack(spacing: 6) {
                Color.sumi.opacity(0.8).frame(width: 10, height: 10)
                Text("Wiederholungen").kleinGedaempft()
                Color.sumi.opacity(0.35).frame(width: 10, height: 10).padding(.leading, 8)
                Text("neue laut Tagesziel").kleinGedaempft()
            }
            .accessibilityHidden(true)
            Text("Heute zählt, was noch offen ist; danach nur schon geplante Wiederholungen.").kleinGedaempft()
        }
        .karte()
    }

    private func tempo(_ tempo: Fahrplan.Tempo) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HeuteEtikett(kanji: "速", text: "Tempo und Prognose")
            Text(tempo.titel).font(.ueberschrift).monospacedDigit()
            if let satz = tempo.satz { Text(satz) }
            Text(tempo.klein).kleinGedaempft()
            if let hinweis = tempo.hinweis {
                Button(hinweis) { wegweiser.oeffne("/einstellungen") }
                    .font(.footnote)
                    .multilineTextAlignment(.leading)
                    .frame(minHeight: 44)
            }
        }
        .karte()
    }

    private func balken(sicher: Double, aufbau: Double, nie: Double, hoehe: CGFloat = 6) -> some View {
        HeuteBalken(teile: [(sicher / 100, .matcha), (aufbau / 100, .yamabuki), (nie / 100, .linie)], hoehe: hoehe)
    }

    private func abdeckung(_ abdeckung: Fahrplan.Abdeckung) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Abdeckung nach Prüfungsgewicht").etikett()
                Spacer()
                ForEach(["gruen", "gelb", "neu"], id: \.self) { Statuspunkt(status: $0) }
            }
            Text(abdeckung.satz)
            balken(sicher: abdeckung.sicher, aufbau: abdeckung.aufbau, nie: abdeckung.nie, hoehe: 10)
            ForEach(abdeckung.bereiche, id: \.name) { bereich in
                DisclosureGroup {
                    ForEach(bereich.themen, id: \.pfad) { thema in
                        Button { wegweiser.oeffne(thema.pfad) } label: {
                            VStack(spacing: 6) {
                                HStack {
                                    Text(thema.name).multilineTextAlignment(.leading)
                                    Spacer()
                                    Text(thema.text).kleinGedaempft()
                                }
                                balken(sicher: thema.sicher, aufbau: thema.aufbau, nie: thema.nie)
                            }
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Öffnet das Thema in Üben.")
                    }
                } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(bereich.name).multilineTextAlignment(.leading)
                        Text(bereich.text).kleinGedaempft()
                        balken(sicher: bereich.sicher, aufbau: bereich.aufbau, nie: bereich.nie)
                    }
                    .frame(minHeight: 44)
                }
            }
            Text("Punkte aus allen bisherigen Prüfungen im Umfang. Im Aufbau: schon geübt, aber noch nicht sicher.").kleinGedaempft()
        }
        .karte()
    }

    private func gewinn(_ themen: [Fahrplan.Gewinn]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HeuteEtikett(kanji: "得", text: "Was jetzt am meisten bringt")
            if themen.isEmpty {
                Text("Alles sitzt. Jetzt helfen Simulationen am meisten.").kleinGedaempft()
            }
            ForEach(themen, id: \.pfad) { thema in
                Button { wegweiser.oeffne(thema.pfad) } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(thema.name).multilineTextAlignment(.leading)
                            Text(thema.text).kleinGedaempft().multilineTextAlignment(.leading)
                        }
                        Spacer()
                        Text(thema.punkte).monospacedDigit()
                        Image(systemName: "chevron.right").foregroundStyle(Color.sumiMittel).accessibilityHidden(true)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Öffnet das Thema in Üben.")
            }
            if !themen.isEmpty { Text("Gewinn = Prüfungspunkte des Themas × (1 − Lernstand).").kleinGedaempft() }
        }
        .karte()
    }

    private func meilensteine(_ meilensteine: [Fahrplan.Meilenstein]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HeuteEtikett(kanji: "日", text: "Meilensteine")
            ForEach(meilensteine) { meilenstein in
                VStack(alignment: .leading, spacing: 2) {
                    Text(meilenstein.datum).kleinGedaempft()
                    Text(meilenstein.titel)
                    Text(meilenstein.text).kleinGedaempft()
                }
                .accessibilityElement(children: .combine)
            }
        }
        .karte()
    }
}

/// Auf dem Server gibt es noch keine Teilaufgaben: derselbe Hinweis wie auf Heute statt eines Fahrplans aus lauter Nullen.
struct HeuteLeerHinweis: View {
    var body: some View {
        ContentUnavailableView("Noch ist der Garten leer.", systemImage: "leaf",
                               description: Text("Auf diesem Server gibt es noch keine Teilaufgaben. Lege dort deine Prüfungen in data/pdfs und starte die Analyse."))
    }
}
