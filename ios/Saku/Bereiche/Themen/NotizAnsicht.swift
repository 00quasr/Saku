import SwiftUI

/// Die Notiz zu einem Thema, Fachbegriff oder Lernfeld, wie sie in der Web-Oberfläche neben dem Graphen steht.
/// Verweise auf andere Notizen sind NavigationLinks mit einer `Notiz` als Wert; der Stapel in ThemenAnsicht öffnet sie.
struct NotizAnsicht: View {
    let notiz: Notiz
    @Environment(Sitzung.self) private var sitzung

    var body: some View {
        Group {
            switch notiz {
            case .thema:
                Laden { try await sitzung.hole(notiz.adresse) as ThemaNotiz } inhalt: { ThemaNotizInhalt(thema: $0) }
                    .navigationTitle("Thema")
            case .begriff:
                Laden { try await sitzung.hole(notiz.adresse) as BegriffNotiz } inhalt: { BegriffNotizInhalt(begriff: $0) }
                    .navigationTitle("Fachbegriff")
            case .lernfeld:
                Laden { try await sitzung.hole(notiz.adresse) as LernfeldNotiz } inhalt: { LernfeldNotizInhalt(feld: $0) }
                    .navigationTitle("Lernfeld")
            }
        }
        // sonst zeigte Laden beim Wechsel der Auswahl noch die vorige Notiz, bei einem Fehler sogar dauerhaft
        .id(notiz)
        .navigationBarTitleDisplayMode(.inline)
        .background(Color.washi)
    }
}

private struct ThemaNotizInhalt: View {
    let thema: ThemaNotiz
    @Environment(Wegweiser.self) private var wegweiser

    var body: some View {
        Blatt {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(thema.stufeZeichen).font(.system(.title3, design: .serif)).foregroundStyle(Color.sumi).accessibilityHidden(true)
                    Text(thema.stufeWort).etikett()
                }
                Text(thema.name).font(.titel).foregroundStyle(Color.sumi)
                Text(thema.kennzahlen).font(.footnote).monospacedDigit().foregroundStyle(Color.sumiMittel)
                LernstandBalken(teile: thema.lernstand)
            }
            VStack(alignment: .leading, spacing: 4) {
                Button("Dieses Thema üben") { wegweiser.oeffne(thema.ueben) }
                    .buttonStyle(SakuKnopf(gefuellt: true))
                if let rechnen = thema.rechnen {
                    Button("Ähnliches rechnen: \(rechnen.titel)") { wegweiser.oeffne(rechnen.ziel) }
                        .font(.footnote)
                        .frame(minHeight: 44)
                }
            }
            if let html = thema.beschreibungHtml {
                Abschnitt("Wissen") { InhaltAnsicht(html: html) }
            }
            if !thema.unterthemen.isEmpty {
                Abschnitt("Unterthemen") {
                    Zeilen(thema.unterthemen) { unterthema in
                        NavigationLink(value: Notiz.thema(unterthema.id)) { ThemaZeile(knoten: unterthema).alsZeile(pfeil: true) }
                    }
                }
            }
            Chips(titel: "Baut auf", verweise: thema.voraussetzungen, notiz: Notiz.thema)
            Chips(titel: "Darauf baut auf", verweise: thema.folgen, notiz: Notiz.thema)
            Chips(titel: "Lernfelder", verweise: thema.lernfelder, notiz: Notiz.lernfeld)
            Chips(titel: "Fachbegriffe", verweise: thema.begriffe, notiz: Notiz.begriff)
            Fundstellen(titel: "Teilaufgaben", fundstellen: thema.teilaufgaben)
        }
    }
}

private struct BegriffNotizInhalt: View {
    let begriff: BegriffNotiz
    @Environment(Sitzung.self) private var sitzung
    /// Von Sensei eben geschrieben; beim nächsten Laden bringt die Notiz sie selbst mit.
    @State private var erklaert: String?
    @State private var laeuft = false
    @State private var meldung: String?

    var body: some View {
        Blatt {
            VStack(alignment: .leading, spacing: 8) {
                Text("Fachbegriff").etikett()
                Text(begriff.name).font(.titel).foregroundStyle(Color.sumi)
                Text(begriff.kennzahlen).font(.footnote).monospacedDigit().foregroundStyle(Color.sumiMittel)
            }
            if let html = begriff.erklaerungHtml ?? erklaert {
                InhaltAnsicht(html: html)
            } else if sitzung.senseiBereit {
                // Sensei schreibt die Erklärung nur auf diesen Tipp hin, nie beim Öffnen der Notiz
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 12) {
                        Button { erklaeren() } label: {
                            HStack(spacing: 6) {
                                Text("先生").accessibilityHidden(true)
                                Text("Sensei erklärt")
                            }
                        }
                        .buttonStyle(SakuKnopf())
                        .disabled(laeuft)
                        if laeuft { ProgressView() }
                    }
                    if let meldung { Text(meldung).font(.footnote).foregroundStyle(Color.sumiMittel) }
                }
            }
            Chips(titel: "Themen", verweise: begriff.themen, notiz: Notiz.thema)
            Chips(titel: "Kommt oft zusammen mit", verweise: begriff.verwandt, notiz: Notiz.begriff)
            Fundstellen(titel: "Fundstellen", fundstellen: begriff.fundstellen)
        }
    }

    private func erklaeren() {
        laeuft = true
        meldung = nil
        Task {
            defer { laeuft = false }
            do {
                erklaert = try await (sitzung.sende("begriffe/\(begriff.id)/erklaeren") as SenseiErklaerung).erklaerungHtml
            } catch {
                if !abgebrochen(error) { meldung = fehlertext(error) }
            }
        }
    }
}

private struct LernfeldNotizInhalt: View {
    let feld: LernfeldNotiz

    var body: some View {
        Blatt {
            VStack(alignment: .leading, spacing: 8) {
                Text(feld.etikett).etikett()
                Text(feld.name).font(.titel).foregroundStyle(Color.sumi)
                Text(feld.kennzahlen).font(.footnote).monospacedDigit().foregroundStyle(Color.sumiMittel)
            }
            if feld.themen.isEmpty {
                Text("Zu diesem Lernfeld gab es in deinem Prüfungsteil noch keine Themen.").foregroundStyle(Color.sumiMittel)
            } else {
                Abschnitt("Themen") {
                    Zeilen(feld.themen) { thema in
                        NavigationLink(value: Notiz.thema(thema.id)) { NotizVerweisZeile(verweis: thema).alsZeile(pfeil: true) }
                    }
                }
            }
        }
    }
}

// MARK: Bausteine der Notizen

/// Rahmen jeder Notiz: scrollt, Lesebreite, Abschnitte mit Luft dazwischen.
private struct Blatt<Inhalt: View>: View {
    @ViewBuilder let inhalt: Inhalt

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) { inhalt }
                .frame(maxWidth: 760, alignment: .leading)
                .padding(16)
                .frame(maxWidth: .infinity)
        }
    }
}

private struct Abschnitt<Inhalt: View>: View {
    let titel: String
    @ViewBuilder let inhalt: Inhalt

    init(_ titel: String, @ViewBuilder inhalt: () -> Inhalt) {
        self.titel = titel
        self.inhalt = inhalt()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(titel).etikett().accessibilityAddTraits(.isHeader)
            inhalt
        }
    }
}

/// Zeilen untereinander in einer Karte, mit Linien dazwischen.
private struct Zeilen<Eintrag: Identifiable, Zeile: View>: View {
    let eintraege: [Eintrag]
    @ViewBuilder let zeile: (Eintrag) -> Zeile

    init(_ eintraege: [Eintrag], @ViewBuilder zeile: @escaping (Eintrag) -> Zeile) {
        self.eintraege = eintraege
        self.zeile = zeile
    }

    var body: some View {
        VStack(spacing: 0) {
            ForEach(eintraege) { eintrag in
                if eintrag.id != eintraege.first?.id { Divider().overlay(Color.linie) }
                zeile(eintrag).buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)
        .background(Color.washiHell, in: RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.linie, lineWidth: 1))
    }
}

private extension View {
    /// Inhalt einer Zeile in `Zeilen`: volle Breite, mindestens 44 pt hoch, überall antippbar.
    func alsZeile(pfeil: Bool = false) -> some View {
        HStack(spacing: 12) {
            self.frame(maxWidth: .infinity, alignment: .leading)
            if pfeil {
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Color.sumiMittel).accessibilityHidden(true)
            }
        }
        .padding(.vertical, 8)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
}

/// Verweise auf andere Notizen als Chips, die umbrechen; ohne Verweise steht nichts da.
private struct Chips: View {
    let titel: String
    let verweise: [NotizVerweis]
    let notiz: (Int) -> Notiz

    var body: some View {
        if !verweise.isEmpty {
            Abschnitt(titel) {
                Umbruch {
                    ForEach(verweise) { verweis in
                        NavigationLink(value: notiz(verweis.id)) {
                            Text(verweis.name)
                                .font(.subheadline)
                                .foregroundStyle(Color.sumi)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(Color.washiHell, in: Capsule())
                                .overlay(Capsule().stroke(Color.linie, lineWidth: 1))
                                // die Kapsel bleibt schlank, die Tippfläche ist 44 pt hoch
                                .frame(minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}

/// Legt Ansichten nebeneinander und bricht um, wenn die Zeile voll ist.
private struct Umbruch: Layout {
    var abstand: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        anordnen(breite: proposal.width ?? .infinity, subviews).groesse
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (ansicht, punkt) in zip(subviews, anordnen(breite: bounds.width, subviews).punkte) {
            ansicht.place(at: CGPoint(x: bounds.minX + punkt.x, y: bounds.minY + punkt.y), proposal: ProposedViewSize(width: bounds.width, height: nil))
        }
    }

    private func anordnen(breite: CGFloat, _ subviews: Subviews) -> (groesse: CGSize, punkte: [CGPoint]) {
        var punkte: [CGPoint] = []
        var x: CGFloat = 0, y: CGFloat = 0, zeilenhoehe: CGFloat = 0, weite: CGFloat = 0
        for ansicht in subviews {
            let groesse = ansicht.sizeThatFits(ProposedViewSize(width: breite, height: nil))
            if x > 0, x + groesse.width > breite {
                x = 0
                y += zeilenhoehe
                zeilenhoehe = 0
            }
            punkte.append(CGPoint(x: x, y: y))
            x += groesse.width + abstand
            zeilenhoehe = max(zeilenhoehe, groesse.height)
            weite = max(weite, x - abstand)
        }
        return (CGSize(width: weite, height: y + zeilenhoehe), punkte)
    }
}

/// Teilaufgaben, in denen das Thema oder der Begriff drankam; ein Tipp öffnet sie im Üben.
private struct Fundstellen: View {
    let titel: String
    let fundstellen: [Fundstelle]
    @Environment(Wegweiser.self) private var wegweiser

    var body: some View {
        if !fundstellen.isEmpty {
            Abschnitt(titel) {
                Zeilen(fundstellen) { fundstelle in
                    Button { wegweiser.oeffne(fundstelle.ziel) } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Statuspunkt(status: fundstelle.status)
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(alignment: .firstTextBaseline) {
                                    Text(fundstelle.titel).foregroundStyle(Color.sumi)
                                    Spacer(minLength: 8)
                                    Text(fundstelle.punkte).font(.footnote).monospacedDigit().foregroundStyle(Color.sumiMittel)
                                }
                                Text(fundstelle.auszug).font(.footnote).foregroundStyle(Color.sumiMittel).lineLimit(2)
                            }
                        }
                        .alsZeile()
                    }
                }
            }
        }
    }
}

/// Punkte des Themas nach Status: der Balken wie in der Web-Oberfläche, darunter dieselben Teile mit Zeichen und Wort,
/// damit der Stand nicht nur an der Farbe hängt.
private struct LernstandBalken: View {
    let teile: [ThemaLernstandTeil]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            GeometryReader { flaeche in
                HStack(spacing: 0) {
                    ForEach(teile, id: \.status) { teil in
                        Self.farbe(teil.status).frame(width: flaeche.size.width * teil.anteil)
                    }
                }
            }
            .frame(height: 6)
            .background(Color.linie)
            .clipShape(Capsule())
            .accessibilityHidden(true)
            Umbruch(abstand: 16) {
                ForEach(teile, id: \.status) { teil in
                    HStack(spacing: 4) {
                        Statuspunkt(status: teil.status, mitWort: true)
                        Text(teil.text).monospacedDigit()
                    }
                    .font(.footnote)
                    .foregroundStyle(Color.sumiMittel)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private static func farbe(_ status: String) -> Color {
        ["gruen": Color.matcha, "gelb": .yamabuki, "rot": .beni][status] ?? .linie
    }
}

/// Der eine primäre Knopf einer Notiz, in Tusche (docs/DESIGN.md).
