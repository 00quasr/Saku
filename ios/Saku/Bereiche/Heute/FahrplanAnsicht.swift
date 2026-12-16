import SwiftUI

/// Fahrplan bis zur Prüfung: Prognose der nächsten Tage, Tempo, Abdeckung nach Prüfungsgewicht, was am meisten bringt
/// und die Meilensteine. Liegt im NavigationStack von Heute.
struct FahrplanAnsicht: View {
    @Environment(Sitzung.self) private var sitzung
    @Environment(Wegweiser.self) private var wegweiser
    /// Der geladene Stand; beim Wechsel des Zeitraums bleibt die Seite stehen, bis der neue da ist.
    @State private var fahrplan: Fahrplan?
    @State private var spanne = 14
    /// Prüfungsbereiche der Abdeckung, deren Themen zu sehen sind.
    @State private var offen: Set<String> = []
    /// Die Zahlen des Kopfs stehen untereinander rechtsbündig.
    @ScaledMetric(relativeTo: .largeTitle) private var zahlbreite: CGFloat = 56

    var body: some View {
        let fahrplan = fahrplan  // hier gelesen, damit die Ansicht dem neuen Stand folgt
        Laden {
            self.fahrplan = try await holen()
        } inhalt: { _ in
            if let fahrplan {
                if fahrplan.leer {
                    FahrplanLeerHinweis()
                } else {
                    SakuSeite(titel: "Fahrplan") {
                        kopf(fahrplan)
                        prognose(fahrplan)
                        tempo(fahrplan.tempo)
                        abdeckung(fahrplan.abdeckung)
                        gewinn(fahrplan.gewinn)
                        if !fahrplan.meilensteine.isEmpty { meilensteine(fahrplan.meilensteine) }
                    }
                }
            }
        }
        .navigationTitle("Fahrplan")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: spanne) {
            // klappt das nicht, bleibt der alte Zeitraum stehen und der Schalter springt zurück
            guard let alt = self.fahrplan, alt.spanne != spanne else { return }
            if let neu = try? await holen() { self.fahrplan = neu } else { spanne = alt.spanne }
        }
    }

    private func holen() async throws -> Fahrplan {
        try await sitzung.hole("fahrplan", ["tage": String(spanne)])
    }

    /// Wie das Bildband der Web-Oberfläche: bis wohin es geht und die drei Zahlen dazu.
    private func kopf(_ fahrplan: Fahrplan) -> some View {
        SakuKopf(bild: "heute", kanji: "日程", wort: "Fahrplan", titel: fahrplan.titel) {
            if let hinweis = fahrplan.hinweis {
                Text(hinweis).font(.subheadline).opacity(0.85)
                Button("Termin eintragen") { wegweiser.oeffne("/einstellungen") }.buttonStyle(SakuKnopf(gefuellt: true)).padding(.top, 12)
            } else {
                // nebeneinander wie im Bildband der Web-Oberfläche, solange nichts umbricht; schmal als Zeilen. Die Etiketten
                // schon großgeschrieben: `etikett()` misst sonst den kleinen Text und kürzt, wenn die Versalien mehr Zeilen brauchen
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: SakuMass.abschnitt) {
                        ForEach(fahrplan.kennzahlen, id: \.etikett) { kennzahl in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(kennzahl.zahl).font(.zahl)
                                Text(kennzahl.etikett.uppercased()).etikett().accessibilityLabel(kennzahl.etikett)
                                Text(kennzahl.text).kleinGedaempft()
                            }
                            .lineLimit(1).fixedSize()
                            .accessibilityElement(children: .combine)
                        }
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(fahrplan.kennzahlen, id: \.etikett) { kennzahl in
                            HStack(alignment: .firstTextBaseline, spacing: 12) {
                                Text(kennzahl.zahl).font(.zahl).frame(minWidth: zahlbreite, alignment: .trailing)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(kennzahl.etikett.uppercased()).etikett().accessibilityLabel(kennzahl.etikett)
                                    Text(kennzahl.text).kleinGedaempft()
                                }
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
                .padding(.top, 12)
            }
        }
    }

    /// Wiederholungen kräftig, neue laut Tagesziel blass darüber; heute in Zinnoberrot. Die Legende zeigt dieselben Töne.
    private func saeule(_ heute: Bool, neu: Bool) -> Color {
        (heute ? Color.shu : Color.sumiMittel).opacity(neu ? 0.4 : 1)
    }

    private func prognose(_ fahrplan: Fahrplan) -> some View {
        let hoechst = CGFloat(max(fahrplan.prognose.map { $0.wdh + $0.neu }.max() ?? 1, 1))
        let saeulen = HStack(alignment: .bottom, spacing: 2) {
            ForEach(fahrplan.prognose) { tag in
                VStack(spacing: 4) {
                    Group {
                        if tag.pruefung {
                            Image(systemName: "flag.fill")
                        } else {
                            Text(tag.wdh + tag.neu > 0 ? "\(tag.wdh + tag.neu)" : " ").monospacedDigit()
                        }
                    }
                    .font(.caption2)
                    VStack(spacing: 1) {
                        Spacer(minLength: 0)
                        if tag.neu > 0 { saeule(tag.heute, neu: true).frame(height: max(2, 96 * CGFloat(tag.neu) / hoechst)) }
                        if tag.wdh > 0 { saeule(tag.heute, neu: false).frame(height: max(2, 96 * CGFloat(tag.wdh) / hoechst)) }
                        Color.linie.frame(height: 1)
                    }
                    .frame(height: 100)
                    .clipShape(UnevenRoundedRectangle(topLeadingRadius: 2, topTrailingRadius: 2))
                    Text("\(tag.buchstabe)\n\(tag.nummer)").font(.caption2).fontWeight(tag.heute ? .semibold : .regular).monospacedDigit()
                        .multilineTextAlignment(.center)
                }
                .foregroundStyle(tag.heute || tag.pruefung ? Color.shu : Color.sumiMittel)
                .frame(minWidth: 20, maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(tag.text)
            }
        }
        return SakuAbschnitt("Wiederholungen · nächste \(fahrplan.spanne) Tage", fuss: "Heute zählt, was noch offen ist; danach nur schon geplante Wiederholungen.") {
            Picker("Zeitraum", selection: $spanne) {
                Text("14 Tage").tag(14)
                Text("30 Tage").tag(30)
            }
            .pickerStyle(.segmented)
            // 30 Säulen passen auf dem iPhone nicht nebeneinander: dann seitlich schieben
            ViewThatFits(in: .horizontal) {
                saeulen
                ScrollView(.horizontal) { saeulen.padding(.bottom, 8) }
            }
            .padding(.top, 4)
            SakuFluss(abstand: 16, zeilenabstand: 4) {
                legende("Wiederholungen", saeule(false, neu: false))
                legende("neue laut Tagesziel", saeule(false, neu: true))
            }
            .accessibilityHidden(true)
        }
        .karte()
    }

    private func legende(_ wort: String, _ farbe: Color) -> some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 2).fill(farbe).frame(width: 10, height: 10)
            Text(wort).kleinGedaempft()
        }
    }

    private func tempo(_ tempo: Fahrplan.Tempo) -> some View {
        SakuAbschnitt("Tempo und Prognose", kanji: "速", fuss: tempo.klein) {
            Text(tempo.titel).font(.ueberschrift).monospacedDigit()
            if let satz = tempo.satz { Text(satz) }
            if let hinweis = tempo.hinweis {
                Button(hinweis) { wegweiser.oeffne("/einstellungen") }.buttonStyle(.verweis).font(.footnote)
            }
        }
        .karte()
    }

    private func balken(sicher: Double, aufbau: Double, nie: Double, hoehe: CGFloat = 4) -> some View {
        SakuBalken(teile: [(sicher / 100, .matcha), (aufbau / 100, .yamabuki), (nie / 100, .linie)], hoehe: hoehe)
    }

    private func abdeckung(_ abdeckung: Fahrplan.Abdeckung) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SakuAbschnitt("Abdeckung nach Prüfungsgewicht") {
                Text(abdeckung.satz)
                balken(sicher: abdeckung.sicher, aufbau: abdeckung.aufbau, nie: abdeckung.nie, hoehe: 8)
                SakuFluss(abstand: 16, zeilenabstand: 4) {
                    ForEach(["gruen", "gelb", "neu"], id: \.self) { Statuspunkt(status: $0, mitWort: true) }
                }
            }
            .padding(SakuMass.rand)
            ForEach(abdeckung.bereiche, id: \.name) { bereich in
                let auf = offen.contains(bereich.name)
                Color.linie.frame(height: 1)
                Button {
                    bewegt { if auf { offen.remove(bereich.name) } else { offen.insert(bereich.name) } }
                } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(bereich.name)
                                Text(bereich.text).kleinGedaempft()
                            }
                            .multilineTextAlignment(.leading)
                            Spacer(minLength: 8)
                            Image(systemName: "chevron.down").font(.footnote.weight(.semibold)).foregroundStyle(Color.sumiMittel)
                                .rotationEffect(.degrees(auf ? 180 : 0)).accessibilityHidden(true)
                        }
                        balken(sicher: bereich.sicher, aufbau: bereich.aufbau, nie: bereich.nie)
                    }
                    .zeile()
                }
                .buttonStyle(.zeile)
                .accessibilityValue(auf ? "Themen eingeblendet" : "Themen ausgeblendet")
                if auf {
                    ForEach(bereich.themen, id: \.pfad) { thema in
                        Button { wegweiser.oeffne(thema.pfad) } label: {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack(alignment: .firstTextBaseline) {
                                    Text(thema.name).font(.subheadline).multilineTextAlignment(.leading)
                                    Spacer(minLength: 12)
                                    Text(thema.text).kleinGedaempft()
                                }
                                balken(sicher: thema.sicher, aufbau: thema.aufbau, nie: thema.nie)
                            }
                            .zeile()
                            .padding(.leading, SakuMass.rand)
                        }
                        .buttonStyle(.zeile)
                        .accessibilityHint("Öffnet das Thema in Üben.")
                        .transition(.opacity)
                    }
                }
            }
            Color.linie.frame(height: 1)
            Text("Punkte aus allen bisherigen Prüfungen im Umfang. Im Aufbau: schon geübt, aber noch nicht sicher.").kleinGedaempft()
                .padding(SakuMass.rand)
        }
        .flaeche()
    }

    private func gewinn(_ themen: [Fahrplan.Gewinn]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SakuAbschnitt("Was jetzt am meisten bringt", kanji: "得",
                          fuss: themen.isEmpty ? "Alles sitzt. Jetzt helfen Simulationen am meisten." : nil) { EmptyView() }
                .padding([.horizontal, .top], SakuMass.rand).padding(.bottom, themen.isEmpty ? SakuMass.rand : 4)
            ForEach(themen, id: \.pfad) { thema in
                Button { wegweiser.oeffne(thema.pfad) } label: {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(thema.name)
                            Text(thema.text).kleinGedaempft()
                        }
                        .multilineTextAlignment(.leading)
                        Spacer(minLength: 8)
                        Text(thema.punkte).font(.subheadline).monospacedDigit()
                        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Color.sumiMittel).accessibilityHidden(true)
                    }
                    .zeile()
                }
                .buttonStyle(.zeile)
                .accessibilityHint("Öffnet das Thema in Üben.")
            }
            if !themen.isEmpty {
                Text("Gewinn = Prüfungspunkte des Themas × (1 − Lernstand).").kleinGedaempft()
                    .padding(.horizontal, SakuMass.rand).padding(.top, 4).padding(.bottom, SakuMass.rand)
            }
        }
        .flaeche()
    }

    private func meilensteine(_ meilensteine: [Fahrplan.Meilenstein]) -> some View {
        SakuAbschnitt("Meilensteine", kanji: "日") {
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
struct FahrplanLeerHinweis: View {
    var body: some View {
        SakuLeer("Noch ist der Garten leer.", text: "Auf diesem Server gibt es noch keine Teilaufgaben. Lege dort deine Prüfungen in data/pdfs und starte die Analyse.",
                 kanji: "庭")
    }
}
