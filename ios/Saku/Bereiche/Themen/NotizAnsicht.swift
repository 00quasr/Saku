import SwiftUI

/// Die Notiz zu einem Thema, Fachbegriff oder Lernfeld, wie sie in der Web-Oberfläche neben dem Graphen steht.
/// Verweise auf andere Notizen sind NavigationLinks mit einer `Notiz` als Wert; der Stapel in ThemenAnsicht öffnet sie.
struct NotizAnsicht: View {
    let notiz: Notiz
    @Environment(Sitzung.self) private var sitzung

    var body: some View {
        Group {
            switch notiz {
            case .thema: Laden { try await sitzung.hole(notiz.adresse) as ThemaNotiz } inhalt: { ThemaNotizInhalt(thema: $0) }
            case .begriff: Laden { try await sitzung.hole(notiz.adresse) as BegriffNotiz } inhalt: { BegriffNotizInhalt(begriff: $0) }
            case .lernfeld: Laden { try await sitzung.hole(notiz.adresse) as LernfeldNotiz } inhalt: { LernfeldNotizInhalt(feld: $0) }
            }
        }
        // sonst zeigte Laden beim Wechsel der Auswahl noch die vorige Notiz, bei einem Fehler sogar dauerhaft
        .id(notiz)
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct ThemaNotizInhalt: View {
    let thema: ThemaNotiz
    @Environment(Wegweiser.self) private var wegweiser

    var body: some View {
        Blatt(titel: thema.name) {
            // die Wachstumsstufe ist das Zeichen der Notiz: 蕾 Knospe
            SakuKopf(bild: "niwa", kanji: thema.stufeZeichen, wort: thema.stufeWort, titel: thema.name, schmal: true)
            VStack(alignment: .leading, spacing: 12) {
                Text(thema.kennzahlen).kleinGedaempft()
                Lernstand(teile: thema.lernstand)
            }
            VStack(alignment: .leading, spacing: 0) {
                Button { wegweiser.oeffne(thema.ueben) } label: { Text("Dieses Thema üben").frame(maxWidth: .infinity) }
                    .buttonStyle(SakuKnopf(gefuellt: true))
                    .frame(maxWidth: 420)
                if let rechnen = thema.rechnen {
                    Button("Ähnliches rechnen: \(rechnen.titel)") { wegweiser.oeffne(rechnen.ziel) }.buttonStyle(.verweis).font(.footnote)
                }
            }
            if let html = thema.beschreibungHtml {
                SakuAbschnitt("Wissen") { InhaltAnsicht(html: html).karte() }.padding(.top, 8)
            }
            if !thema.unterthemen.isEmpty {
                SakuAbschnitt("Unterthemen") {
                    SakuGruppe {
                        ForEach(thema.unterthemen) { unterthema in
                            NavigationLink(value: Notiz.thema(unterthema.id)) { ThemaZeile(knoten: unterthema).alsZeile() }.buttonStyle(.zeile)
                        }
                    }
                }
                .padding(.top, 8)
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
        Blatt(titel: begriff.name) {
            SakuKopf(bild: "niwa", kanji: "庭", wort: "Fachbegriff", titel: begriff.name, schmal: true)
            Text(begriff.kennzahlen).kleinGedaempft()
            if let html = begriff.erklaerungHtml ?? erklaert {
                // das Dokument bringt Senseis Linie und Etikett selbst mit
                InhaltAnsicht(html: html).transition(.tusche)
            } else if sitzung.senseiBereit {
                // Sensei schreibt die Erklärung nur auf diesen Tipp hin, nie beim Öffnen der Notiz
                VStack(alignment: .leading, spacing: 8) {
                    SenseiEtikett()
                    HStack(spacing: 12) {
                        Button("Sensei erklärt") { erklaeren() }.buttonStyle(SakuKnopf()).disabled(laeuft)
                        if laeuft { ProgressView().tint(Color.ai) }
                    }
                    if let meldung { Text(meldung).kleinGedaempft() }
                }
                .senseiLinie()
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
        Blatt(titel: feld.name) {
            SakuKopf(bild: "niwa", kanji: "庭", wort: feld.etikett, titel: feld.name, schmal: true)
            Text(feld.kennzahlen).kleinGedaempft()
            if feld.themen.isEmpty {
                Text("Zu diesem Lernfeld gab es in deinem Prüfungsteil noch keine Themen.").foregroundStyle(Color.sumiMittel)
            } else {
                SakuAbschnitt("Themen") {
                    SakuGruppe {
                        ForEach(feld.themen) { thema in
                            NavigationLink(value: Notiz.thema(thema.id)) { NotizVerweisZeile(verweis: thema).alsZeile() }.buttonStyle(.zeile)
                        }
                    }
                }
                .padding(.top, 8)
            }
        }
    }
}

// MARK: Bausteine der Notizen

/// Seite einer Notiz. Breit (iPad) schwebt die Leiste der Bereiche über der Spalte: dort trägt nur der Kopf den Namen,
/// ein Titel in der Navigationsleiste schimmerte darunter durch.
private struct Blatt<Inhalt: View>: View {
    let titel: String
    @ViewBuilder let inhalt: Inhalt
    @Environment(\.horizontalSizeClass) private var breite

    var body: some View {
        SakuSeite(titel: breite == .compact ? titel : nil) { inhalt }
    }
}

private extension View {
    /// Inhalt einer Zeile in `SakuGruppe`, die eine Notiz öffnet: volle Breite, Pfeil, überall antippbar.
    func alsZeile() -> some View {
        HStack(spacing: 12) {
            self.frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Color.sumiMittel).accessibilityHidden(true)
        }
        .zeile()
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
            SakuAbschnitt(titel) {
                UebenFluss(abstand: 8, zeilenabstand: 0) {
                    ForEach(verweise) { verweis in
                        NavigationLink(value: notiz(verweis.id)) {
                            // wie `SakuChip`: die Form bleibt schlank, die Tippfläche ist 44 pt hoch
                            Text(verweis.name)
                                .font(.footnote)
                                .foregroundStyle(Color.sumi)
                                .padding(.horizontal, 12).padding(.vertical, 8)
                                .background(Color.washiHell, in: Capsule())
                                .overlay(Capsule().strokeBorder(Color.linie, lineWidth: 1))
                                .frame(minHeight: SakuMass.tippflaeche)
                        }
                        .buttonStyle(.zeile)
                    }
                }
                .padding(.vertical, -8)
            }
            .padding(.top, 8)
        }
    }
}

/// Teilaufgaben, in denen das Thema oder der Begriff drankam; ein Tipp öffnet sie im Üben.
private struct Fundstellen: View {
    let titel: String
    let fundstellen: [Fundstelle]
    @Environment(Wegweiser.self) private var wegweiser

    var body: some View {
        if !fundstellen.isEmpty {
            SakuAbschnitt(titel) {
                SakuGruppe {
                    ForEach(fundstellen) { fundstelle in
                        Button { wegweiser.oeffne(fundstelle.ziel) } label: {
                            HStack(alignment: .firstTextBaseline, spacing: 12) {
                                Statuspunkt(status: fundstelle.status)
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(alignment: .firstTextBaseline) {
                                        Text(fundstelle.titel).foregroundStyle(Color.sumi)
                                        Spacer(minLength: 8)
                                        Text(fundstelle.punkte).kleinGedaempft()
                                    }
                                    Text(fundstelle.auszug).kleinGedaempft().lineLimit(2)
                                }
                                .multilineTextAlignment(.leading)
                            }
                            .zeile()
                        }
                        .buttonStyle(.zeile)
                        .accessibilityHint("Öffnet die Teilaufgabe in Üben.")
                    }
                }
            }
            .padding(.top, 8)
        }
    }
}

/// Punkte des Themas nach Status: der Balken wie in der Web-Oberfläche, darunter dieselben Teile mit Zeichen und Wort,
/// damit der Stand nicht nur an der Farbe hängt.
private struct Lernstand: View {
    let teile: [ThemaLernstandTeil]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SakuBalken(teile: teile.map { ($0.anteil, ["gruen": Color.matcha, "gelb": .yamabuki, "rot": .beni][$0.status] ?? .linie) })
                .background(Color.linie, in: Capsule())
            UebenFluss(abstand: 16, zeilenabstand: 4) {
                ForEach(teile, id: \.status) { teil in
                    HStack(spacing: 6) {
                        Statuspunkt(status: teil.status, mitWort: true)
                        Text(teil.text).kleinGedaempft()
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}
