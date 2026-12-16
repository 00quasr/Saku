import SwiftUI

/// Einstieg in den Bereich Heute (Reiter in Bereiche.swift): was heute ansteht, Countdown, Prüfungsreife, nächste Station.
/// Der Fahrplan liegt eine Ebene tiefer und ist auch das Ziel `/fahrplan`.
struct HeuteAnsicht: View {
    @Environment(Sitzung.self) private var sitzung
    @Environment(Wegweiser.self) private var wegweiser
    /// Der geladene Stand oder die Antwort auf den eingetragenen Termin.
    @State private var heute: Heute?
    @State private var fahrplanOffen = false

    var body: some View {
        let heute = heute  // hier gelesen, damit die Ansicht dem neuen Stand folgt
        NavigationStack {
            Laden {
                self.heute = try await sitzung.hole("heute") as Heute
            } inhalt: { _ in
                if let heute {
                    if heute.leer {
                        SakuLeer("Noch ist der Garten leer.", text: "Auf diesem Server gibt es noch keine Teilaufgaben. Lege dort deine Prüfungen in data/pdfs und starte die Analyse.",
                                 kanji: "庭")
                    } else {
                        HeuteInhalt(heute: heute, fahrplanOffen: $fahrplanOffen) { self.heute = $0 }
                    }
                }
            }
            .navigationTitle("Heute")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(isPresented: $fahrplanOffen) { FahrplanAnsicht() }
        }
        .onChange(of: wegweiser.ziel, initial: true) {
            if let ziel = wegweiser.abholen(.heute) { fahrplanOffen = ziel.rest == ["fahrplan"] }
        }
    }
}

private struct HeuteInhalt: View {
    let heute: Heute
    @Binding var fahrplanOffen: Bool
    let geaendert: (Heute) -> Void
    @Environment(Wegweiser.self) private var wegweiser
    @State private var zweispaltig = false

    var body: some View {
        SakuSeite(titel: "Heute", breite: zweispaltig ? SakuMass.weit : SakuMass.lesebreite) {
            kopf
            if zweispaltig {
                HStack(alignment: .top, spacing: SakuMass.rand) {
                    VStack(spacing: SakuMass.rand) { links }
                    VStack(spacing: SakuMass.rand) { rechts }
                }
            } else {
                links
                rechts
            }
        }
        // zwei Spalten erst, wenn jede noch Lesebreite hat: iPad mini quer, nicht hochkant
        .onGeometryChange(for: Bool.self) { $0.size.width >= 900 } action: { zweispaltig = $0 }
    }

    @ViewBuilder private var links: some View {
        if heute.termin.tage ?? -1 < 0 {
            HeuteTermin(termin: heute.termin, geaendert: geaendert)
        }
        if let simulation = heute.simulation {
            verweis("Eine Simulation läuft noch.", "Weiter zur Simulation") { wegweiser.oeffne(simulation) }
        }
        plan
        if let station = heute.station { naechste(station) }
    }

    @ViewBuilder private var rechts: some View {
        reife
        lernserie
        if !heute.themen.isEmpty { themen }
        if !heute.luecken.isEmpty { luecken }
        if let rueckblick = heute.rueckblick { woche(rueckblick) }
        verweis("Fahrplan", "Prognose, Tempo und Abdeckung bis zur Prüfung") { fahrplanOffen = true }
    }

    /// Das Cockpit wie im Bildband der Web-Oberfläche: Gruß, Satz zum Tag, Start und der Countdown.
    private var kopf: some View {
        SakuKopf(bild: "heute", kanji: "今日", wort: heute.datum, gross: true) {
            // breit steht der Countdown rechts im Band wie in der Web-Oberfläche, schmal unter dem Start
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .bottom, spacing: SakuMass.abschnitt) {
                    start
                    Spacer(minLength: 0)
                    countdown(rechts: true)
                }
                VStack(alignment: .leading, spacing: 12) {
                    start
                    countdown(rechts: false)
                }
            }
        }
    }

    /// Gruß, Satz zum Tag und die Knöpfe zum Loslegen.
    private var start: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(heute.grussJapanisch) \(heute.gruss)").font(.titel).accessibilityLabel(heute.gruss).accessibilityAddTraits(.isHeader)
            // お疲れ様: der Dank für getane Arbeit, nur zum Ansehen
            Text(heute.ziel.erreicht ? "\(heute.satz) お疲れ様." : heute.satz).opacity(0.85).accessibilityLabel(heute.satz)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { knoepfe }
                VStack(spacing: 8) { knoepfe }
            }
            .frame(maxWidth: 420)
            .padding(.top, 12)
        }
    }

    /// Tage bis zur Prüfung, führt zum Fahrplan; ohne Termin oder danach übernimmt die Karte `HeuteTermin`.
    @ViewBuilder private func countdown(rechts: Bool) -> some View {
        if let tage = heute.termin.tage, tage >= 0 {
            let zahl = Text("\(tage)").font(.zahlGross)
            let worte = VStack(alignment: rechts ? .trailing : .leading, spacing: 2) {
                Text(heute.termin.text)
                if let datum = heute.termin.datum { Text("\(datum) · Fahrplan").kleinGedaempft() }
            }
            Button { fahrplanOffen = true } label: {
                if rechts {
                    VStack(alignment: .trailing, spacing: 0) {
                        zahl
                        worte
                    }
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        zahl
                        worte
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).opacity(0.7).accessibilityHidden(true)
                    }
                }
            }
            .buttonStyle(.zeile)
            .accessibilityElement(children: .combine)
            .accessibilityHint("Öffnet den Fahrplan.")
        }
    }

    @ViewBuilder private var knoepfe: some View {
        Button { wegweiser.oeffne(heute.weiter.pfad) } label: {
            Text(heute.weiter.titel).frame(maxWidth: .infinity)
        }
        .buttonStyle(SakuKnopf(gefuellt: true))
        ForEach(heute.knoepfe, id: \.pfad) { knopf in
            Button { wegweiser.oeffne(knopf.pfad) } label: {
                Text(knopf.titel).monospacedDigit().lineLimit(1).frame(maxWidth: .infinity)
            }
            .buttonStyle(SakuKnopf())
        }
    }

    private var plan: some View {
        let ziel = heute.ziel
        return SakuAbschnitt("Tagesplan", zusatz: "\(ziel.erledigt) von \(ziel.ziel) erledigt") {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 112), alignment: .leading)], alignment: .leading, spacing: 16) {
                SakuKennzahl(ziel.neuOffen, "Neu")
                SakuKennzahl(ziel.wdhOffen, "Wiederholen")
                SakuKennzahl(ziel.fehlerkorb, "Fehlerkorb")
                SakuKennzahl(ziel.minuten, "Minuten")
            }
            SakuFortschritt(anteil: ziel.ziel > 0 ? Double(ziel.erledigt) / Double(ziel.ziel) : 1)  // nichts zu tun heißt geschafft
                .accessibilityLabel("Tagesziel")
                .accessibilityValue("\(ziel.erledigt) von \(ziel.ziel) erledigt")
            Text("Neue Teilaufgaben kommen in der Reihenfolge deines Lernpfads, fällige Wiederholungen zuerst.").kleinGedaempft()
            if let rechnen = heute.rechnen {
                Button { wegweiser.oeffne(rechnen.pfad) } label: {
                    HStack(spacing: 8) {
                        Text("算").font(.kanji).foregroundStyle(Color.shu).accessibilityHidden(true)
                        Text(rechnen.text).font(.subheadline).monospacedDigit().layoutPriority(1)  // bei großer Schrift weicht die Linie
                        if rechnen.ziel > 0 {
                            SakuFortschritt(anteil: Double(rechnen.gerechnet) / Double(rechnen.ziel)).frame(maxWidth: 96).accessibilityHidden(true)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: rechnen.ziel > 0 && rechnen.gerechnet >= rechnen.ziel ? "checkmark" : "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Color.sumiMittel)
                            .accessibilityHidden(true)
                    }
                    .frame(minHeight: SakuMass.tippflaeche)
                }
                .buttonStyle(.zeile)
                .padding(.vertical, -8)  // die Tippfläche ist höher als die Zeile
            }
        }
        .karte()
    }

    private var reife: some View {
        let reife = heute.reife
        return Button { fahrplanOffen = true } label: {
            SakuAbschnitt("Prüfungsreife", fuss: reife.satz) {
                let enso = Enso(prozent: reife.prozent, mankai: reife.mankai).frame(width: 112, height: 112)
                let legende = VStack(alignment: .leading, spacing: 8) {
                    ForEach([("gruen", reife.gruen), ("gelb", reife.gelb), ("rot", reife.rot), ("neu", reife.neu)], id: \.0) { status, anzahl in
                        HStack {
                            Statuspunkt(status: status, mitWort: true)
                            Spacer(minLength: 12)
                            Text("\(anzahl)").font(.footnote).monospacedDigit()
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                // bei großer Schrift rutscht die Liste unter das Ensō statt aus der Karte
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 24) {
                        enso
                        legende
                    }
                    VStack(alignment: .leading, spacing: 16) {
                        enso
                        legende
                    }
                }
                // 満開: volle Blüte, nur zum Ansehen
                if reife.mankai { Text("満開").font(.kanji).foregroundStyle(Color.shu).accessibilityHidden(true) }
            }
            .karte()
        }
        .buttonStyle(.zeile)
        .accessibilityHint("Öffnet den Fahrplan.")
    }

    private func naechste(_ station: Heute.Station) -> some View {
        Button { wegweiser.oeffne(station.pfad) } label: {
            SakuAbschnitt("Nächste Station", kanji: "道", zusatz: "\(station.position) / \(station.anzahl)", fuss: station.text) {
                Text(station.titel).font(.ueberschrift).multilineTextAlignment(.leading)
                // Trittsteine: leicht unregelmäßig, die aktuelle Station größer und in Zinnoberrot; der Weg dazwischen
                // ist durchgezogen, wo er schon gegangen ist
                HStack(spacing: 4) {
                    ForEach(Array(station.steine.enumerated()), id: \.offset) { stelle, stein in
                        if stelle > 0 {
                            Path { weg in
                                weg.move(to: CGPoint(x: 0, y: 0.5))
                                weg.addLine(to: CGPoint(x: 12, y: 0.5))
                            }
                            .stroke(Color.sumiMittel, style: StrokeStyle(lineWidth: 1, dash: station.steine[stelle - 1] == "fertig" ? [] : [1, 3]))
                            .frame(width: 12, height: 1)
                        }
                        Ellipse()
                            .fill(stein == "aktuell" ? Color.shu : stein == "fertig" ? Color.sumi : Color.clear)
                            .overlay(Ellipse().strokeBorder(stein == "aktuell" ? Color.shu : stein == "fertig" ? Color.sumi : Color.sumiMittel, lineWidth: 1.5))
                            .frame(width: (stein == "aktuell" ? 18 : 14) + CGFloat(stelle % 3) - 1, height: stein == "aktuell" ? 18 : 14)
                            .rotationEffect(.degrees(Double(stelle % 3) * 9 - 9))
                            .frame(height: 20)
                    }
                }
                .accessibilityHidden(true)
            }
            .karte()
        }
        .buttonStyle(.zeile)
    }

    private var lernserie: some View {
        let serie = heute.lernserie
        // „3 Tage in Folge“: die Zahl groß und leicht, der Rest daneben
        let rest = serie.text.hasPrefix("\(serie.tage) ") ? String(serie.text.dropFirst("\(serie.tage) ".count)) : nil
        return SakuAbschnitt("Lernserie", kanji: "連") {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if let rest {
                    Text("\(serie.tage)").font(.zahl)
                    Text(rest)
                } else {
                    Text(serie.text).font(.ueberschrift)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(serie.text)
            SakuFluss(abstand: 8, zeilenabstand: 8) {
                ForEach(Array(serie.woche.enumerated()), id: \.offset) { stelle, tag in
                    HeuteTag(tag: tag, heuteOffen: stelle == serie.woche.count - 1 && tag.uebungen == 0)
                }
            }
        }
        .karte()
    }

    private var themen: some View {
        let groesst = max(heute.themen.map(\.punkte).max() ?? 1, 1)
        return VStack(alignment: .leading, spacing: 0) {
            SakuEtikett(kanji: "庭", text: "Hier liegen die Punkte").accessibilityAddTraits(.isHeader)
                .padding([.horizontal, .top], SakuMass.rand).padding(.bottom, 4)
            ForEach(heute.themen, id: \.pfad) { thema in
                Button { wegweiser.oeffne(thema.pfad) } label: {
                    VStack(spacing: 8) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(thema.name).multilineTextAlignment(.leading)
                            Spacer(minLength: 12)
                            Text("\(Int(thema.punkte.rounded())) P.").kleinGedaempft()
                        }
                        SakuBalken(teile: [(thema.gruen / groesst, .matcha), (thema.gelb / groesst, .yamabuki), (thema.rot / groesst, .beni),
                                           ((thema.punkte - thema.gruen - thema.gelb - thema.rot) / groesst, .linie)])
                    }
                    .zeile()
                }
                .buttonStyle(.zeile)
                .accessibilityHint("Öffnet das Thema in Üben.")
            }
        }
        .padding(.bottom, 4)
        .flaeche()
    }

    private var luecken: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                SakuEtikett(kanji: "隙", text: "Deine typischen Lücken").accessibilityAddTraits(.isHeader)
                Spacer(minLength: 12)
                Text("aus Senseis Bewertungen").kleinGedaempft()
            }
            .padding([.horizontal, .top], SakuMass.rand).padding(.bottom, 4)
            ForEach(Array(heute.luecken.enumerated()), id: \.offset) { _, luecke in
                Button { wegweiser.oeffne(luecke.pfad) } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(alignment: .firstTextBaseline) {
                            Text("\(Text(luecke.operator).fontWeight(.medium)) · \(luecke.thema)").multilineTextAlignment(.leading)
                            Spacer(minLength: 12)
                            Text("\(luecke.anzahl)×").kleinGedaempft()
                        }
                        Text("z. B. \(luecke.beispiel)").kleinGedaempft().multilineTextAlignment(.leading).lineLimit(2)
                    }
                    .zeile()
                }
                .buttonStyle(.zeile)
            }
        }
        .padding(.bottom, 4)
        .flaeche()
    }

    private func woche(_ rueckblick: Heute.Rueckblick) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SakuAbschnitt("Diese Woche", kanji: "週", zusatz: "letzte 7 Tage") {
                ForEach(rueckblick.zahlen, id: \.text) { zahl in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(zahl.zahl).font(.system(.title2, weight: .light)).monospacedDigit()
                        Text(zahl.text)
                        if let zusatz = zahl.zusatz { Text(zusatz).kleinGedaempft() }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(SakuMass.rand)
            if let thema = rueckblick.staerkstes {
                Color.linie.frame(height: 1)
                Button { wegweiser.oeffne(thema.pfad) } label: { SakuZeile("Stärkstes Thema: \(thema.name)", text: thema.text) }.buttonStyle(.zeile)
            }
            if let thema = rueckblick.schwaechstes {
                Color.linie.frame(height: 1)
                Button { wegweiser.oeffne(thema.pfad) } label: { SakuZeile("Schwächstes Thema: \(thema.name)", text: thema.text) }.buttonStyle(.zeile)
            }
        }
        .flaeche()
    }

    private func verweis(_ titel: String, _ text: String, aktion: @escaping () -> Void) -> some View {
        Button(action: aktion) { SakuZeile(titel, text: text) }.buttonStyle(.zeile).flaeche()
    }
}

/// Ein Tag der Lernserie: gelernt gefüllt in Zinnoberrot, heute noch offen gestrichelt.
private struct HeuteTag: View {
    let tag: Heute.Lernserie.Tag
    let heuteOffen: Bool
    @ScaledMetric(relativeTo: .caption2) private var kante: CGFloat = 28

    var body: some View {
        Text(tag.buchstabe)
            .font(.caption2)
            .foregroundStyle(tag.uebungen > 0 ? Color.washiHell : heuteOffen ? Color.shu : Color.sumiMittel)
            .frame(width: kante, height: kante)
            .background(Circle().fill(tag.uebungen > 0 ? Color.shu : Color.clear))
            .overlay(Circle().strokeBorder(tag.uebungen > 0 || heuteOffen ? Color.shu : Color.linie,
                                           style: StrokeStyle(lineWidth: 1, dash: heuteOffen ? [3, 3] : [])))
            .accessibilityLabel(tag.text)
    }
}

/// Ohne Termin die Frage danach mit den offiziellen IHK-Terminen als Vorschlag; liegt er zurück, der Weg zu den Einstellungen.
/// Den Countdown selbst trägt der Kopf.
private struct HeuteTermin: View {
    let termin: Heute.Termin
    let geaendert: (Heute) -> Void
    @Environment(Sitzung.self) private var sitzung
    @Environment(Wegweiser.self) private var wegweiser
    @State private var wahl = Date()
    @State private var fehler: String?

    var body: some View {
        if termin.tage != nil {
            Button { wegweiser.oeffne("/einstellungen") } label: { SakuZeile(termin.text, text: "Neuen Termin eintragen") }
                .buttonStyle(.zeile)
                .flaeche()
        } else {
            SakuAbschnitt(termin.text) {
                HStack {
                    DatePicker("Prüfungstermin", selection: $wahl, in: Date()..., displayedComponents: .date)
                    Button("Eintragen") { eintragen(Tagesdatum.text(wahl)) }.buttonStyle(SakuKnopf())
                }
                if !termin.vorschlaege.isEmpty {
                    SakuFluss(abstand: 8, zeilenabstand: 0) {
                        ForEach(termin.vorschlaege) { vorschlag in
                            SakuChip(titel: "\(vorschlag.name) · \(vorschlag.anzeige)") { eintragen(vorschlag.datum) }
                        }
                    }
                }
                if let fehler { SakuHinweis(fehler, art: .fehler) }
            }
            .karte()
        }
    }

    private func eintragen(_ datum: String) {
        Task {
            do {
                geaendert(try await sitzung.sende("heute/termin", ["datum": datum]))
            } catch {
                if !abgebrochen(error) { fehler = fehlertext(error) }
            }
        }
    }
}
