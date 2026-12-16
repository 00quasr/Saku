import SwiftUI

/// Eine Karte im Fokusmodus: Aufgabe lesen, antworten, prüfen oder Lösung aufdecken, sich selbst bewerten.
/// Ab etwa iPad-mini-quer steht der Kontext links und bleibt stehen, Aufgabe und Arbeit laufen rechts.
struct UebenKarteAnsicht: View {
    @Bindable var uebung: Uebung
    let karte: UebenKarte
    @State private var flaeche = CGSize.zero
    @Environment(\.dynamicTypeSize) private var schriftgroesse
    @Environment(\.horizontalSizeClass) private var klasse

    private var t: Teilaufgabe { karte.teilaufgabe }
    private static let aufgedeckt = "aufgedeckt"
    private static let antwort = "antwort"
    /// Der Reiter ist zu sehen: Die Tastatur eines anderen Bereichs bewegt diese Karte nicht.
    @State private var sichtbar = false

    var body: some View {
        ScrollViewReader { rolle in
            if flaeche.width >= 1000, let kontext = t.kontextHtml {
                HStack(alignment: .top, spacing: 0) {
                    ScrollView { InhaltAnsicht(html: kontext).padding([.horizontal, .bottom], SakuMass.rand) }
                        .frame(width: flaeche.width * 0.42)
                    Color.linie.frame(width: 1).ignoresSafeArea(edges: .bottom)
                    SakuSeite(titel: uebung.runde.rundenname) { arbeit(mitKontext: false, rolle) }
                }
            } else {
                SakuSeite(titel: uebung.runde.rundenname) { arbeit(mitKontext: true, rolle) }
            }
        }
        .background(Color.washi.ignoresSafeArea())
        .onGeometryChange(for: CGSize.self) { $0.size } action: { flaeche = $0 }
        .scrollDismissesKeyboard(.immediately)
        .toolbar { werkzeuge }
    }

    @ViewBuilder private func arbeit(mitKontext: Bool, _ rolle: ScrollViewProxy) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            UebenKopf(runde: uebung.runde.rundenname)
            fortschritt
        }
        if let rueckmeldung = uebung.runde.rueckmeldung { SakuHinweis(rueckmeldung) }
        kopf
        if mitKontext, let kontext = t.kontextHtml { InhaltAnsicht(html: kontext) }
        if let aufgabe = t.aufgabeHtml { InhaltAnsicht(html: aufgabe).karte() }
        AntwortEingabe(antwort: t.antwort, wert: $uebung.wert, marken: uebung.pruefung?.marken).padding(.top, 8)
            .id(Self.antwort)
            // Freitext: das ganze Feld rückt über die Tastatur; von selbst zeigt iOS nur die Zeile mit der Schreibmarke
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidShowNotification)) { _ in
                if sichtbar, t.antwort.art == .frei { bewegt { rolle.scrollTo(Self.antwort, anchor: .bottom) } }
            }
            .onAppear { sichtbar = true }
            .onDisappear { sichtbar = false }
        if t.antwort.sandbox { sandbox }
        if let fehler = uebung.fehler { SakuHinweis(fehler, art: .fehler) }
        // die Lösung erscheint dort, wo eben der Knopf war: Der Blick bleibt, wo er ist
        if uebung.aufgedeckt {
            UebenAufgedeckt(pruefung: uebung.pruefung, loesung: uebung.loesung, vorschlag: uebung.vorschlag) { ergebnis in
                tun { await uebung.bewerten(ergebnis) }
            }
            .disabled(uebung.laeuft)
            .transition(.tusche)
            .padding(.vertical, 8)  // Luft zu den Leisten, wenn Urteil oder Bewertung am Rand landen
            .id(Self.aufgedeckt)
            // Lösung und Bewertung rücken ins Bild, auch wenn der Knopf am unteren Rand stand: so wenig wie nötig, und
            // noch einmal, sobald der Lösungshinweis seine Höhe kennt. Passt nicht alles, beginnt es oben.
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { hoehe in
                bewegt { rolle.scrollTo(Self.aufgedeckt, anchor: hoehe > flaeche.height ? .top : nil) }
            }
        } else {
            aufdecken
        }
        UebenSenseiAnsicht(uebung: uebung, teilaufgabe: t.id).padding(.top, 8)
        verweise
    }

    /// Tastatur weg, dann der Aufruf: sonst verdeckt sie, was er zeigt.
    private func tun(_ arbeit: @escaping @MainActor () async -> Void) {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        Task { await arbeit() }
    }

    // MARK: Kopf

    private var fortschritt: some View {
        let runde = uebung.runde
        return HStack(spacing: 12) {
            SakuFortschritt(anteil: Double(min(runde.erledigt, runde.gesamt)) / Double(max(runde.gesamt, 1)))
            Text("\(runde.erledigt) / \(runde.gesamt)").kleinGedaempft()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Fortschritt: \(runde.rundenname)")
        .accessibilityValue("\(runde.erledigt) von \(runde.gesamt)")
    }

    @ViewBuilder private var kopf: some View {
        VStack(alignment: .leading, spacing: 4) {
            if !karte.themaPfad.isEmpty { Text(karte.themaPfad.joined(separator: " › ")).etikett() }
            let kennung = Text([t.kennung, t.punkteText].compactMap { $0 }.joined(separator: " · "))
                .font(.subheadline.weight(.medium)).monospacedDigit().foregroundStyle(Color.sumi)
            // der Status rutscht unter die Kennung, wenn beides nicht in eine Zeile passt
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) {
                    kennung.lineLimit(1)
                    Spacer(minLength: 12)
                    Statuspunkt(status: t.status, mitWort: true)
                }
                VStack(alignment: .leading, spacing: 4) {
                    kennung
                    Statuspunkt(status: t.status, mitWort: true)
                }
            }
            Text(karte.stand).kleinGedaempft().accessibilityLabel(karte.standVorlesen)
            if let warum = karte.warum { Label(warum, systemImage: "clock").font(.footnote).monospacedDigit().foregroundStyle(Color.sumiMittel) }
        }
        if let hinweis = karte.hinweis { SakuHinweis(hinweis) }
        if let muster = karte.muster {
            UebenFluss(abstand: 8, zeilenabstand: 0) {
                Text(muster.titel).kleinGedaempft().frame(minHeight: SakuMass.tippflaeche)
                UebenVerweisKnopf(verweis: UebenVerweis(titel: "Alle üben", pfad: muster.pfad))
            }
            .font(.footnote)
            .padding(.vertical, -8)  // die Tippfläche ist höher als die Zeile
        }
        if !karte.operatoren.isEmpty { UebenOperatoren(operatoren: karte.operatoren).padding(.vertical, -8) }
    }

    @ToolbarContentBuilder private var werkzeuge: some ToolbarContent {
        if uebung.zurueckMoeglich {
            ToolbarItem(placement: .topBarLeading) {
                Button("Zurück", systemImage: "arrow.uturn.backward") { tun { await uebung.zurueck() } }
                    .accessibilityHint("Zeigt die vorige Teilaufgabe noch einmal und nimmt ihre Bewertung zurück.")
                    .disabled(uebung.laeuft)
            }
        }
        ToolbarItemGroup(placement: .topBarTrailing) {
            Button(uebung.markiert ? "Markiert" : "Markieren", systemImage: uebung.markiert ? "star.fill" : "star") {
                tun { await uebung.markieren() }
            }
            .accessibilityAddTraits(uebung.markiert ? .isSelected : [])
            // breit teilt sich die Leiste den Platz mit den Bereichen: als Wort verschwände der Knopf hinter „…“
            if klasse == .compact {
                Button("Überspringen") { tun { await uebung.ueberspringen() } }
            } else {
                Button("Überspringen", systemImage: "forward.end") { tun { await uebung.ueberspringen() } }
            }
        }
    }

    // MARK: Arbeit

    @ViewBuilder private var sandbox: some View {
        UebenFluss {
            Button { tun { await uebung.sqlAusfuehren() } } label: { Label("Ausführen", systemImage: "play") }
            Button { tun { await uebung.sqlTabellen() } } label: { Label("Tabellen ansehen", systemImage: "tablecells") }
        }
        .buttonStyle(SakuKnopf())
        .disabled(uebung.laeuft)
        if let fehler = uebung.sqlFehler { SakuHinweis(fehler, art: .fehler) }
        if let ergebnis = uebung.sqlErgebnis { InhaltAnsicht(html: ergebnis).transition(.tusche) }
    }

    /// Bis zum Aufdecken; danach stehen dort Lösung und Bewertung.
    private var aufdecken: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { knoepfe }
            VStack(spacing: 8) { knoepfe }
        }
        .frame(maxWidth: 420)
        .disabled(uebung.laeuft)
    }

    @ViewBuilder private var knoepfe: some View {
        if t.pruefbar {
            Button { tun { await uebung.pruefen() } } label: { Text("Prüfen").frame(maxWidth: .infinity) }
                .buttonStyle(SakuKnopf(gefuellt: true))
            Button { tun { await uebung.loesungZeigen() } } label: { Text("Nur Lösung zeigen").frame(maxWidth: .infinity) }
                .buttonStyle(SakuKnopf())
        } else {
            Button { tun { await uebung.loesungZeigen() } } label: { Text("Lösung zeigen").frame(maxWidth: .infinity) }
                .buttonStyle(SakuKnopf(gefuellt: true))
        }
    }

    /// Wohin es von dieser Karte aus weitergehen kann, leise unter einer Linie.
    @ViewBuilder private var verweise: some View {
        if karte.rechenart != nil || !karte.aehnlich.isEmpty {
            // die Tippflächen der Zeilen (44 pt) greifen ineinander, sonst stünden die Sätze zu weit auseinander; sehr große
            // Schrift füllt sie selbst
            let eng: CGFloat = schriftgroesse.isAccessibilitySize ? 0 : -12
            VStack(alignment: .leading, spacing: eng) {
                Color.linie.frame(height: 1).padding(.bottom, 16)
                if let rechenart = karte.rechenart {
                    UebenFluss(abstand: 12, zeilenabstand: eng) {
                        Text("Ähnliches rechnen, mit immer neuen Zahlen:").kleinGedaempft().frame(minHeight: SakuMass.tippflaeche)
                        UebenVerweisKnopf(verweis: rechenart)
                    }
                }
                if !karte.aehnlich.isEmpty {
                    UebenFluss(abstand: 12, zeilenabstand: eng) {
                        Text("Kam so ähnlich auch dran:").kleinGedaempft().frame(minHeight: SakuMass.tippflaeche)
                        ForEach(karte.aehnlich, id: \.pfad) { UebenVerweisKnopf(verweis: $0) }
                    }
                }
            }
            .font(.footnote)
            .padding(.top, 8)
        }
    }
}

/// IHK-Operatoren der Aufgabe („Nennen“, „Erläutern“) als Chips; ein Tipp klappt auf, was sie verlangen. Maschinelle Hilfe
/// trägt Indigo wie in der Web-Oberfläche.
private struct UebenOperatoren: View {
    let operatoren: [UebenOperator]
    @State private var offen = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Button { bewegt { offen.toggle() } } label: {
                HStack(spacing: 8) {
                    UebenFluss(abstand: 8, zeilenabstand: 4) {
                        ForEach(operatoren, id: \.name) { eintrag in
                            Text(eintrag.name).font(.caption.weight(.semibold)).foregroundStyle(Color.ai)
                                .padding(.horizontal, 10).padding(.vertical, 2)
                                .background(Color.ai.opacity(0.1), in: Capsule())
                                .overlay(Capsule().strokeBorder(Color.ai.opacity(0.45), lineWidth: 1))
                        }
                        Text(operatoren.count > 1 ? "IHK-Operatoren: Was wird verlangt?" : "IHK-Operator: Was wird verlangt?").kleinGedaempft()
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.down").font(.footnote.weight(.semibold)).foregroundStyle(Color.sumiMittel)
                        .rotationEffect(.degrees(offen ? 180 : 0)).accessibilityHidden(true)
                }
                .frame(minHeight: SakuMass.tippflaeche)
            }
            .buttonStyle(.zeile)
            .accessibilityValue(offen ? "eingeblendet" : "ausgeblendet")
            if offen {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(operatoren, id: \.name) { eintrag in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(eintrag.name).fontWeight(.semibold)
                            Text(eintrag.erklaerung)
                        }
                    }
                }
                .font(.footnote)
                .foregroundStyle(Color.sumi)
                .padding(.horizontal, SakuMass.rand).padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.washiHell)
                .overlay(alignment: .leading) { Color.ai.frame(width: 2) }
                .clipShape(UnevenRoundedRectangle(bottomTrailingRadius: SakuMass.radius, topTrailingRadius: SakuMass.radius))
                .padding(.bottom, 8)
                .transition(.opacity)
            }
        }
    }
}
