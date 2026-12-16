import SwiftUI

/// Eine Karte im Fokusmodus: Aufgabe lesen, antworten, prüfen oder Lösung aufdecken, sich selbst bewerten.
/// Ab etwa iPad-mini-quer steht der Kontext links und bleibt stehen, Aufgabe und Arbeit laufen rechts.
struct UebenKarteAnsicht: View {
    @Bindable var uebung: Uebung
    let karte: UebenKarte

    private var t: Teilaufgabe { karte.teilaufgabe }

    var body: some View {
        GeometryReader { flaeche in
            if flaeche.size.width >= 1000, let kontext = t.kontextHtml {
                HStack(alignment: .top, spacing: 0) {
                    ScrollView { InhaltAnsicht(html: kontext).padding(20) }
                        .frame(width: flaeche.size.width * 0.42)
                    Divider()
                    arbeit(mitKontext: false)
                }
            } else {
                arbeit(mitKontext: true)
            }
        }
        .toolbar { werkzeuge }
    }

    private func arbeit(mitKontext: Bool) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                fortschritt
                if let rueckmeldung = uebung.runde.rueckmeldung { Text(rueckmeldung).font(.subheadline).karte() }
                kopf
                TeilaufgabeAnsicht(teilaufgabe: t, mitKontext: mitKontext)
                AntwortEingabe(antwort: t.antwort, wert: $uebung.wert, marken: uebung.pruefung?.marken)
                if t.antwort.sandbox { sandbox }
                aufdecken
                if let fehler = uebung.fehler { UebenMeldung(text: fehler) }
                UebenSenseiAnsicht(uebung: uebung, teilaufgabe: t.id)
                if uebung.aufgedeckt {
                    UebenAufgedeckt(pruefung: uebung.pruefung, loesung: uebung.loesung, vorschlag: uebung.vorschlag) { ergebnis in
                        tun { await uebung.bewerten(ergebnis) }
                    }
                    .disabled(uebung.laeuft)
                }
                verweise
            }
            .padding(16)
            .frame(maxWidth: 760, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.immediately)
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
            ProgressView(value: Double(min(runde.erledigt, runde.gesamt)), total: Double(max(runde.gesamt, 1))).tint(Color.shu)
            Text("\(runde.erledigt) / \(runde.gesamt)").font(.footnote).monospacedDigit().foregroundStyle(Color.sumiMittel)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Fortschritt: \(runde.rundenname)")
        .accessibilityValue("\(runde.erledigt) von \(runde.gesamt)")
    }

    @ViewBuilder private var kopf: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !karte.themaPfad.isEmpty { Text(karte.themaPfad.joined(separator: " › ")).etikett() }
            HStack(alignment: .firstTextBaseline) {
                Text([t.kennung, t.punkteText].compactMap { $0 }.joined(separator: " · ")).font(.subheadline.weight(.medium))
                Spacer()
                Statuspunkt(status: t.status, mitWort: true)
            }
            Text(karte.stand).accessibilityLabel(karte.standVorlesen)
            if let warum = karte.warum { Label(warum, systemImage: "clock") }
        }
        .font(.footnote)
        .foregroundStyle(Color.sumiMittel)
        if let hinweis = karte.hinweis { Text(hinweis).font(.subheadline).karte() }
        if let muster = karte.muster {
            VStack(alignment: .leading, spacing: 0) {
                Text(muster.titel).font(.footnote).foregroundStyle(Color.sumiMittel)
                UebenVerweisKnopf(verweis: UebenVerweis(titel: "Alle üben", pfad: muster.pfad)).font(.footnote)
            }
        }
        if !karte.operatoren.isEmpty {
            DisclosureGroup {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(karte.operatoren, id: \.name) { eintrag in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(eintrag.name).fontWeight(.semibold)
                            Text(eintrag.erklaerung)
                        }
                    }
                }
                .font(.footnote)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 8)
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(karte.operatoren.map(\.name).joined(separator: " · ")).font(.footnote.weight(.semibold)).foregroundStyle(Color.ai)
                    Text(karte.operatoren.count > 1 ? "IHK-Operatoren: Was wird verlangt?" : "IHK-Operator: Was wird verlangt?")
                        .font(.footnote).foregroundStyle(Color.sumiMittel)
                }
                .frame(minHeight: 44)
            }
        }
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
            Button("Überspringen") { tun { await uebung.ueberspringen() } }
        }
    }

    // MARK: Arbeit

    @ViewBuilder private var sandbox: some View {
        HStack(spacing: 12) {
            Button { tun { await uebung.sqlAusfuehren() } } label: { Label("Ausführen", systemImage: "play") }
                .buttonStyle(SakuKnopf())
            Button { tun { await uebung.sqlTabellen() } } label: { Label("Tabellen ansehen", systemImage: "tablecells") }
                .frame(minHeight: 44)
        }
        .disabled(uebung.laeuft)
        if let fehler = uebung.sqlFehler { UebenMeldung(text: fehler) }
        if let ergebnis = uebung.sqlErgebnis { InhaltAnsicht(html: ergebnis) }
    }

    /// Bis zum Aufdecken; danach stehen dort Lösung und Bewertung.
    @ViewBuilder private var aufdecken: some View {
        if !uebung.aufgedeckt {
            HStack(spacing: 12) {
                if t.pruefbar {
                    Button("Prüfen") { tun { await uebung.pruefen() } }.buttonStyle(SakuKnopf(gefuellt: true))
                    Button("Nur Lösung zeigen") { tun { await uebung.loesungZeigen() } }.buttonStyle(SakuKnopf())
                } else {
                    Button("Lösung zeigen") { tun { await uebung.loesungZeigen() } }.buttonStyle(SakuKnopf(gefuellt: true))
                }
                if uebung.laeuft { ProgressView() }
            }
            .disabled(uebung.laeuft)
        }
    }

    @ViewBuilder private var verweise: some View {
        if let rechenart = karte.rechenart {
            VStack(alignment: .leading, spacing: 0) {
                Text("Ähnliches rechnen, mit immer neuen Zahlen:").foregroundStyle(Color.sumiMittel)
                UebenVerweisKnopf(verweis: rechenart)
            }
            .font(.footnote)
        }
        if !karte.aehnlich.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Text("Kam so ähnlich auch dran:").foregroundStyle(Color.sumiMittel)
                ForEach(karte.aehnlich, id: \.pfad) { UebenVerweisKnopf(verweis: $0) }
            }
            .font(.footnote)
        }
    }
}

/// Satz, wenn etwas nicht geklappt hat (auch: die SQL-Anweisung läuft nicht).
struct UebenMeldung: View {
    let text: String

    var body: some View {
        Label(text, systemImage: "exclamationmark.triangle").font(.footnote).foregroundStyle(Color.beni)
    }
}
