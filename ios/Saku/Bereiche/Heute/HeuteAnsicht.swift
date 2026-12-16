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
                        ContentUnavailableView("Noch ist der Garten leer.", systemImage: "leaf",
                                               description: Text("Auf diesem Server gibt es noch keine Teilaufgaben. Lege dort deine Prüfungen in data/pdfs und starte die Analyse."))
                    } else {
                        HeuteInhalt(heute: heute, fahrplanOffen: $fahrplanOffen) { self.heute = $0 }
                    }
                }
            }
            .background(Color.washi)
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
        ScrollView {
            Group {
                if zweispaltig {
                    HStack(alignment: .top, spacing: 16) {
                        VStack(spacing: 16) { links }
                        VStack(spacing: 16) { rechts }
                    }
                } else {
                    VStack(spacing: 16) {
                        links
                        rechts
                    }
                }
            }
            .frame(maxWidth: zweispaltig ? 1100 : 760)
            .padding(16)
            .frame(maxWidth: .infinity)
        }
        .foregroundStyle(Color.sumi)
        // zwei Spalten erst, wenn jede noch Lesebreite hat: iPad mini quer, nicht hochkant
        .onGeometryChange(for: Bool.self) { $0.size.width >= 900 } action: { zweispaltig = $0 }
    }

    @ViewBuilder private var links: some View {
        kopf
        HeuteTermin(termin: heute.termin, fahrplanOffen: $fahrplanOffen, geaendert: geaendert)
        if let simulation = heute.simulation {
            HeuteZeile(titel: "Eine Simulation läuft noch.", text: "Weiter zur Simulation") { wegweiser.oeffne(simulation) }.karte()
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
        HeuteZeile(titel: "Fahrplan", text: "Prognose, Tempo und Abdeckung bis zur Prüfung") { fahrplanOffen = true }.karte()
    }

    private var kopf: some View {
        VStack(alignment: .leading, spacing: 12) {
            HeuteEtikett(kanji: "今日", text: heute.datum)
            Text("\(heute.grussJapanisch) \(heute.gruss)").font(.titel).accessibilityLabel(heute.gruss)
            // お疲れ様: der Dank für getane Arbeit, nur zum Ansehen
            Text(heute.ziel.erreicht ? "\(heute.satz) お疲れ様." : heute.satz).accessibilityLabel(heute.satz)
            Button { wegweiser.oeffne(heute.weiter.pfad) } label: {
                Text(heute.weiter.titel).font(.headline).foregroundStyle(Color.washi).frame(maxWidth: .infinity, minHeight: 32)
            }
            .buttonStyle(.borderedProminent)
            .tint(Color.sumi)
            ForEach(heute.knoepfe, id: \.pfad) { knopf in
                Button { wegweiser.oeffne(knopf.pfad) } label: {
                    Text(knopf.titel).monospacedDigit().frame(maxWidth: .infinity, minHeight: 28)
                }
                .buttonStyle(.bordered)
                .tint(Color.sumi)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var plan: some View {
        let ziel = heute.ziel
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Tagesplan").etikett()
                Spacer()
                Text("\(ziel.erledigt) von \(ziel.ziel) erledigt").kleinGedaempft()
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), alignment: .leading)], alignment: .leading, spacing: 12) {
                zahl(ziel.neuOffen, "Neu")
                zahl(ziel.wdhOffen, "Wiederholen")
                zahl(ziel.fehlerkorb, "Fehlerkorb")
                zahl(ziel.minuten, "Minuten")
            }
            ProgressView(value: ziel.ziel > 0 ? Double(min(ziel.erledigt, ziel.ziel)) : 1, total: Double(max(ziel.ziel, 1)))  // nichts zu tun heißt geschafft
                .tint(Color.sumi)
                .accessibilityLabel("Tagesziel")
                .accessibilityValue("\(ziel.erledigt) von \(ziel.ziel) erledigt")
            Text("Neue Teilaufgaben kommen in der Reihenfolge deines Lernpfads, fällige Wiederholungen zuerst.").kleinGedaempft()
            if let rechnen = heute.rechnen {
                Button { wegweiser.oeffne(rechnen.pfad) } label: {
                    HStack(spacing: 8) {
                        Text("算").accessibilityHidden(true)
                        Text(rechnen.text).monospacedDigit()
                        if rechnen.ziel > 0 {
                            ProgressView(value: Double(min(rechnen.gerechnet, rechnen.ziel)), total: Double(rechnen.ziel)).tint(Color.sumi)
                        } else {
                            Spacer()
                        }
                        Image(systemName: rechnen.ziel > 0 && rechnen.gerechnet >= rechnen.ziel ? "checkmark" : "chevron.right")
                            .foregroundStyle(Color.sumiMittel)
                            .accessibilityHidden(true)
                    }
                    .font(.subheadline)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .karte()
    }

    private func zahl(_ zahl: Int, _ wort: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(zahl)").font(.title.weight(.light)).monospacedDigit()
            Text(wort).etikett()
        }
        .accessibilityElement(children: .combine)
    }

    private var reife: some View {
        let reife = heute.reife
        return Button { fahrplanOffen = true } label: {
            VStack(alignment: .leading, spacing: 12) {
                Text("Prüfungsreife").etikett()
                HStack(spacing: 24) {
                    Enso(prozent: reife.prozent, mankai: reife.mankai).frame(width: 112, height: 112)
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach([("gruen", reife.gruen), ("gelb", reife.gelb), ("rot", reife.rot), ("neu", reife.neu)], id: \.0) { status, anzahl in
                            HStack {
                                Statuspunkt(status: status, mitWort: true)
                                Spacer()
                                Text("\(anzahl)").font(.footnote).monospacedDigit()
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
                // 満開: volle Blüte, nur zum Ansehen
                Text(reife.mankai ? "満開 \(reife.satz)" : reife.satz).kleinGedaempft().accessibilityLabel(reife.satz)
            }
            .karte()
        }
        .buttonStyle(.plain)
        .accessibilityHint("Öffnet den Fahrplan.")
    }

    private func naechste(_ station: Heute.Station) -> some View {
        Button { wegweiser.oeffne(station.pfad) } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    HeuteEtikett(kanji: "道", text: "Nächste Station")
                    Spacer()
                    Text("\(station.position) / \(station.anzahl)").kleinGedaempft()
                }
                Text(station.titel).font(.ueberschrift).multilineTextAlignment(.leading)
                // Trittsteine: leicht unregelmäßig, die aktuelle Station größer und in Zinnoberrot
                HStack(spacing: 14) {
                    ForEach(Array(station.steine.enumerated()), id: \.offset) { stelle, stein in
                        Ellipse()
                            .fill(stein == "aktuell" ? Color.shu : stein == "fertig" ? Color.sumi : Color.clear)
                            .overlay(Ellipse().stroke(stein == "aktuell" ? Color.shu : stein == "fertig" ? Color.sumi : Color.sumiMittel, lineWidth: 1.5))
                            .frame(width: (stein == "aktuell" ? 18 : 14) + CGFloat(stelle % 3) - 1, height: stein == "aktuell" ? 18 : 14)
                    }
                }
                .frame(minHeight: 20)
                .accessibilityHidden(true)
                Text(station.text).kleinGedaempft()
            }
            .karte()
        }
        .buttonStyle(.plain)
    }

    private var lernserie: some View {
        VStack(alignment: .leading, spacing: 8) {
            HeuteEtikett(kanji: "連", text: "Lernserie")
            Text(heute.lernserie.text).font(.ueberschrift).monospacedDigit()
            HStack(spacing: 6) {
                ForEach(Array(heute.lernserie.woche.enumerated()), id: \.offset) { stelle, tag in
                    let heuteOffen = stelle == heute.lernserie.woche.count - 1 && tag.uebungen == 0
                    Text(tag.buchstabe)
                        .font(.caption2)
                        .foregroundStyle(tag.uebungen > 0 ? Color.washiHell : heuteOffen ? Color.shu : Color.sumiMittel)
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(tag.uebungen > 0 ? Color.shu : Color.clear))
                        .overlay(Circle().stroke(tag.uebungen > 0 || heuteOffen ? Color.shu : Color.linie,
                                                 style: StrokeStyle(lineWidth: 1, dash: heuteOffen ? [3, 3] : [])))
                        .accessibilityLabel(tag.text)
                }
            }
        }
        .karte()
    }

    private var themen: some View {
        let groesst = max(heute.themen.map(\.punkte).max() ?? 1, 1)
        return VStack(alignment: .leading, spacing: 4) {
            HeuteEtikett(kanji: "庭", text: "Hier liegen die Punkte")
            ForEach(heute.themen, id: \.pfad) { thema in
                Button { wegweiser.oeffne(thema.pfad) } label: {
                    VStack(spacing: 6) {
                        HStack {
                            Text(thema.name).multilineTextAlignment(.leading)
                            Spacer()
                            Text("\(Int(thema.punkte.rounded())) P.").kleinGedaempft()
                        }
                        HeuteBalken(teile: [(thema.gruen / groesst, .matcha), (thema.gelb / groesst, .yamabuki), (thema.rot / groesst, .beni),
                                            ((thema.punkte - thema.gruen - thema.gelb - thema.rot) / groesst, .linie)])
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Öffnet das Thema in Üben.")
            }
        }
        .karte()
    }

    private var luecken: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                HeuteEtikett(kanji: "隙", text: "Deine typischen Lücken")
                Spacer()
                Text("aus Senseis Bewertungen").kleinGedaempft()
            }
            ForEach(Array(heute.luecken.enumerated()), id: \.offset) { _, luecke in
                Button { wegweiser.oeffne(luecke.pfad) } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text("\(Text(luecke.operator).bold()) · \(luecke.thema)").multilineTextAlignment(.leading)
                            Spacer()
                            Text("\(luecke.anzahl)×").kleinGedaempft()
                        }
                        Text("z. B. \(luecke.beispiel)").kleinGedaempft().multilineTextAlignment(.leading)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .karte()
    }

    private func woche(_ rueckblick: Heute.Rueckblick) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                HeuteEtikett(kanji: "週", text: "Diese Woche")
                Spacer()
                Text("letzte 7 Tage").kleinGedaempft()
            }
            ForEach(rueckblick.zahlen, id: \.text) { zahl in
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(zahl.zahl).font(.title3).monospacedDigit()
                    Text(zahl.text)
                    if let zusatz = zahl.zusatz { Text(zusatz).kleinGedaempft() }
                }
                .accessibilityElement(children: .combine)
            }
            if let thema = rueckblick.staerkstes {
                HeuteZeile(titel: "Stärkstes Thema: \(thema.name)", text: thema.text) { wegweiser.oeffne(thema.pfad) }
            }
            if let thema = rueckblick.schwaechstes {
                HeuteZeile(titel: "Schwächstes Thema: \(thema.name)", text: thema.text) { wegweiser.oeffne(thema.pfad) }
            }
        }
        .karte()
    }
}

/// Countdown bis zur Prüfung; ohne Termin die Frage danach mit den offiziellen IHK-Terminen als Vorschlag.
private struct HeuteTermin: View {
    let termin: Heute.Termin
    @Binding var fahrplanOffen: Bool
    let geaendert: (Heute) -> Void
    @Environment(Sitzung.self) private var sitzung
    @Environment(Wegweiser.self) private var wegweiser
    @State private var wahl = Date()
    @State private var fehler: String?

    var body: some View {
        Group {
            if let tage = termin.tage, tage >= 0 {
                Button { fahrplanOffen = true } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text("\(tage)").font(.zahlGross)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(termin.text)
                            if let datum = termin.datum { Text("\(datum) · Fahrplan").kleinGedaempft() }
                        }
                        Spacer()
                        Image(systemName: "chevron.right").foregroundStyle(Color.sumiMittel).accessibilityHidden(true)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityHint("Öffnet den Fahrplan.")
            } else if termin.tage != nil {
                HeuteZeile(titel: termin.text, text: "Neuen Termin eintragen") { wegweiser.oeffne("/einstellungen") }
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Text(termin.text).etikett()
                    DatePicker("Prüfungstermin", selection: $wahl, in: Date()..., displayedComponents: .date)
                    Button("Eintragen") { eintragen(Tagesdatum.text(wahl)) }.buttonStyle(.bordered).tint(Color.sumi)
                    ForEach(termin.vorschlaege) { vorschlag in
                        Button("\(vorschlag.name) · \(vorschlag.anzeige)") { eintragen(vorschlag.datum) }
                            .font(.footnote)
                            .frame(minHeight: 44)
                    }
                    if let fehler { Text(fehler).font(.footnote).foregroundStyle(Color.beni) }
                }
            }
        }
        .karte()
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

/// Etikett mit Kanji davor: das Kanji schmückt nur, das deutsche Wort trägt die Bedeutung.
struct HeuteEtikett: View {
    let kanji: String
    let text: String

    var body: some View {
        HStack(spacing: 6) {
            Text(kanji).font(.system(.footnote, design: .serif)).foregroundStyle(Color.sumiMittel).accessibilityHidden(true)
            Text(text).etikett()
        }
    }
}

/// Gestapelter Balken aus Anteilen (0 bis 1) der Breite; die Zahlen dazu stehen als Text daneben.
struct HeuteBalken: View {
    let teile: [(anteil: Double, farbe: Color)]
    var hoehe: CGFloat = 6

    var body: some View {
        GeometryReader { flaeche in
            HStack(spacing: 0) {
                ForEach(Array(teile.enumerated()), id: \.offset) { _, teil in
                    teil.farbe.frame(width: flaeche.size.width * min(max(teil.anteil, 0), 1))
                }
            }
            .clipShape(Capsule())
        }
        .frame(height: hoehe)
        .accessibilityHidden(true)
    }
}

/// Zeile zum Antippen mit Pfeil, mindestens 44 pt hoch.
private struct HeuteZeile: View {
    let titel: String
    let text: String
    let aktion: () -> Void

    var body: some View {
        Button(action: aktion) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(titel).multilineTextAlignment(.leading)
                    Text(text).kleinGedaempft().multilineTextAlignment(.leading)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(Color.sumiMittel).accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

extension Text {
    /// Metadaten: klein, gedämpft, Ziffern tabellarisch.
    func kleinGedaempft() -> some View {
        font(.footnote).monospacedDigit().foregroundStyle(Color.sumiMittel)
    }
}
