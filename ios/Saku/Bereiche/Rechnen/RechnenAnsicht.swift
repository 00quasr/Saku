import SwiftUI

/// Einstieg in den Bereich Rechnen 算 (Reiter in Bereiche.swift): Übersicht der Arten, von dort zur Aufgabe, zum Sprint,
/// zur Probeprüfung und zur Formelsammlung.
struct RechnenAnsicht: View {
    @Environment(Sitzung.self) private var sitzung
    @Environment(Wegweiser.self) private var wegweiser
    @State private var pfad: [RechnenSeite] = []
    /// Zählt hoch, wenn man zur Übersicht zurückkommt: Stand, Fälliges und Tagesziel haben sich geändert.
    @State private var stand = 0

    var body: some View {
        NavigationStack(path: $pfad) {
            Laden(kennung: stand) {
                try await sitzung.hole("rechnen") as Rechnen.Uebersicht
            } inhalt: { uebersicht in
                RechnenUebersichtAnsicht(uebersicht: uebersicht)
            }
            .navigationTitle("Rechnen")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: RechnenSeite.self) { seite in
                switch seite {
                case .aufgabe(let art, let seed, let gemischt): RechenaufgabeAnsicht(art: art, seed: seed, gemischt: gemischt)
                case .sprint: RechensprintAnsicht()
                case .probe(let id): RechenprobeAnsicht(id: id)
                case .formeln: FormelsammlungAnsicht()
                case .formel(let karte): FormelkarteAnsicht(karte: karte)
                }
            }
        }
        .onChange(of: wegweiser.ziel, initial: true) { oeffnen() }
        .onChange(of: pfad) { if pfad.isEmpty { stand += 1 } }
    }

    /// Ziel aus einem anderen Bereich oder einem Link (`RechnenSeite(ziel:)`); ohne Seite die Übersicht.
    private func oeffnen() {
        guard let ziel = wegweiser.abholen(.rechnen) else { return }
        pfad = RechnenSeite(ziel: ziel).map { [$0] } ?? []
    }
}

private struct RechnenUebersichtAnsicht: View {
    let uebersicht: Rechnen.Uebersicht

    var body: some View {
        SakuSeite(titel: "Rechnen") {
            kopf
            SakuGruppe {
                verweis(.sprint, "Sprint", "\(uebersicht.sprint.anzahl) Aufgaben in \(uebersicht.sprint.minuten) Minuten, mit Note.", zeichen: "timer")
                verweis(.probe(id: nil), "Probeprüfung", "\(uebersicht.probe.anzahl) Aufgaben in \(uebersicht.probe.minuten) Minuten, wie im Prüfungsheft.", zeichen: "checklist")
                verweis(.formeln, "Formelsammlung", "Formeln, Merksätze und ein Beispiel zu jeder Art.", zeichen: "sum")
            }
            ForEach(uebersicht.gruppen) { gruppe in
                SakuAbschnitt(gruppe.name) {
                    SakuGruppe {
                        ForEach(gruppe.arten) { art in
                            NavigationLink(value: RechnenSeite.aufgabe(art: art.art, seed: nil)) { zeile(art) }.buttonStyle(.zeile)
                        }
                    }
                }
                .padding(.top, 8)
            }
            Text("Fällig ist, was zu deiner Prüfung gehört und noch nie, zuletzt unsicher oder seit über einer Woche nicht gerechnet wurde. „Gemischt üben“ nimmt das zuerst.")
                .kleinGedaempft()
        }
    }

    /// Wie das Bildband der Web-Oberfläche: worum es geht, der Start und das Tagesziel.
    private var kopf: some View {
        let heute = uebersicht.heute
        return SakuKopf(bild: "keiko", kanji: "算", wort: "Rechnen", titel: "Rechentrainer") {
            Text("Unbegrenzt neue Aufgaben wie in der Prüfung, sofort geprüft, mit Rechenweg.\(heute.gerechnet > 0 ? " Heute \(heute.richtig) von \(heute.gerechnet) richtig." : "")")
                .font(.subheadline).opacity(0.85)
            NavigationLink(value: RechnenSeite.aufgabe(art: nil, seed: nil)) {
                Text(uebersicht.faellig > 0 ? "Gemischt üben · \(uebersicht.faellig) fällig" : "Gemischt üben").monospacedDigit().frame(maxWidth: .infinity)
            }
            .buttonStyle(SakuKnopf(gefuellt: true))
            .frame(maxWidth: 420)
            .padding(.top, 12)
            if heute.ziel > 0 {
                HStack(spacing: 12) {
                    Text("Heute \(heute.gerechnet) / \(heute.ziel)").font(.subheadline).monospacedDigit().layoutPriority(1)
                    SakuFortschritt(anteil: Double(heute.gerechnet) / Double(heute.ziel))
                    if heute.gerechnet >= heute.ziel { Image(systemName: "checkmark").font(.footnote.weight(.semibold)) }
                }
                .frame(maxWidth: 420)
                .padding(.top, 8)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Tagesziel: heute \(heute.gerechnet) von \(heute.ziel) Rechenaufgaben\(heute.gerechnet >= heute.ziel ? ", geschafft" : "")")
            }
        }
    }

    private func verweis(_ seite: RechnenSeite, _ titel: String, _ text: String, zeichen: String) -> some View {
        NavigationLink(value: seite) {
            SakuZeile(titel, text: text) {
                Image(systemName: zeichen).font(.subheadline).foregroundStyle(Color.sumi)
                    .frame(width: 32, height: 32)
                    .background(Color.washi, in: RoundedRectangle(cornerRadius: SakuMass.radius))
                    .overlay(RoundedRectangle(cornerRadius: SakuMass.radius).strokeBorder(Color.linie, lineWidth: 1))
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)  // das Zeichen bleibt im Kasten, der Text daneben wächst
                    .accessibilityHidden(true)
            }
        }
        .buttonStyle(.zeile)
    }

    private func zeile(_ art: Rechnen.Uebersicht.Art) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                // bei großer Schrift rutscht „fällig“ unter den Titel
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(art.titel).foregroundStyle(Color.sumi).lineLimit(1)
                        if art.faellig { faellig }
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(art.titel).foregroundStyle(Color.sumi)
                        if art.faellig { faellig }
                    }
                }
                Text(art.beschreibung).kleinGedaempft()
                HStack(spacing: 8) {
                    // gefüllt = richtig, leer = falsch; der Satz daneben sagt dasselbe in Zahlen
                    if !art.letzte.isEmpty {
                        HStack(spacing: 4) {
                            ForEach(Array(art.letzte.enumerated()), id: \.offset) { _, richtig in
                                Circle()
                                    .fill(richtig == 1 ? Color.matcha : Color.clear)
                                    .overlay(Circle().strokeBorder(richtig == 1 ? Color.matcha : Color.beni, lineWidth: 1.5))
                                    .frame(width: 8, height: 8)
                            }
                        }
                        .accessibilityHidden(true)
                    }
                    Text(art.stand).kleinGedaempft()
                }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 8)
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Color.sumiMittel).accessibilityHidden(true)
        }
        .zeile()
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var faellig: some View {
        Text("fällig").font(.caption2.weight(.medium)).foregroundStyle(Color.sumiMittel)
            .padding(.horizontal, 8).padding(.vertical, 2)
            .overlay(Capsule().strokeBorder(Color.sumiMittel, lineWidth: 1))
    }
}
