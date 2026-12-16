import SwiftUI

/// Was im Bereich Rechnen auf der Übersicht liegen kann.
enum RechnenSeite: Hashable {
    /// Ohne Art: „Gemischt üben“, der Server wählt. Ohne Seed: eine neue Aufgabe.
    case aufgabe(art: String?, seed: Int?)
    case sprint
    case formeln
    case formel(Rechnen.Formelsammlung.Karte)
}

/// Einstieg in den Bereich Rechnen 算 (Reiter in Bereiche.swift): Übersicht der Arten, von dort zur Aufgabe, zum Sprint
/// und zur Formelsammlung.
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
            .background(Color.washi)
            .navigationTitle("Rechnen")
            .navigationDestination(for: RechnenSeite.self) { seite in
                switch seite {
                case .aufgabe(let art, let seed): RechenaufgabeAnsicht(art: art, seed: seed)
                case .sprint: RechensprintAnsicht()
                case .formeln: FormelsammlungAnsicht()
                case .formel(let karte): FormelkarteAnsicht(karte: karte)
                }
            }
        }
        .onChange(of: wegweiser.ziel, initial: true) { oeffnen() }
        .onChange(of: pfad) { if pfad.isEmpty { stand += 1 } }
    }

    /// Ziel aus einem anderen Bereich oder einem Link: `/rechnen/subnetz?seed=5`, `/rechnen/formeln`, `/rechnen/sprint`.
    private func oeffnen() {
        guard let ziel = wegweiser.abholen(.rechnen) else { return }
        switch ziel.rest.first {
        case nil, "probe": pfad = []  // die Probeprüfung gibt es in der App noch nicht
        case "formeln": pfad = [.formeln]
        case "sprint": pfad = [.sprint]
        case "gemischt": pfad = [.aufgabe(art: nil, seed: nil)]
        case let art?: pfad = [.aufgabe(art: art, seed: ziel.parameter["seed"].flatMap { Int($0) })]
        }
    }
}

private struct RechnenUebersichtAnsicht: View {
    let uebersicht: Rechnen.Uebersicht

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                start
                ForEach(uebersicht.gruppen) { gruppe in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(gruppe.name).etikett().accessibilityAddTraits(.isHeader)
                        VStack(spacing: 0) {
                            ForEach(gruppe.arten) { art in
                                NavigationLink(value: RechnenSeite.aufgabe(art: art.art, seed: nil)) { zeile(art) }
                                    .buttonStyle(.plain)
                                if art.id != gruppe.arten.last?.id { Divider().overlay(Color.linie) }
                            }
                        }
                        .padding(.horizontal, 16)
                        .background(Color.washiHell, in: RoundedRectangle(cornerRadius: 6))
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.linie, lineWidth: 1))
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
        }
    }

    private var start: some View {
        let heute = uebersicht.heute
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("算").font(.ueberschrift).accessibilityHidden(true)
                Text("Rechentrainer").etikett()
            }
            Text("Unbegrenzt neue Aufgaben wie in der Prüfung, sofort geprüft, mit Rechenweg.")
                .font(.subheadline).foregroundStyle(Color.sumiMittel)

            NavigationLink(value: RechnenSeite.aufgabe(art: nil, seed: nil)) {
                Text(uebersicht.faellig > 0 ? "Gemischt üben · \(uebersicht.faellig) fällig" : "Gemischt üben")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(SakuKnopf(gefuellt: true))
            .controlSize(.large)

            if heute.ziel > 0 {
                HStack(spacing: 10) {
                    Text("Heute \(heute.gerechnet) / \(heute.ziel)").monospacedDigit()
                    ProgressView(value: Double(min(heute.gerechnet, heute.ziel)), total: Double(heute.ziel)).tint(Color.matcha)
                    if heute.gerechnet >= heute.ziel { Image(systemName: "checkmark").foregroundStyle(Color.matcha) }
                }
                .font(.subheadline)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Tagesziel: heute \(heute.gerechnet) von \(heute.ziel) Rechenaufgaben\(heute.gerechnet >= heute.ziel ? ", geschafft" : "")")
            }
            if heute.gerechnet > 0 {
                Text("Heute \(heute.richtig) von \(heute.gerechnet) richtig.").font(.subheadline).foregroundStyle(Color.sumiMittel)
            }

            NavigationLink(value: RechnenSeite.sprint) {
                Label("Sprint: \(uebersicht.sprint.anzahl) Aufgaben, \(uebersicht.sprint.minuten) Minuten", systemImage: "timer")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(SakuKnopf())
            .controlSize(.large)
            NavigationLink(value: RechnenSeite.formeln) {
                Label("Formelsammlung", systemImage: "sum").frame(maxWidth: .infinity)
            }
            .buttonStyle(SakuKnopf())
            .controlSize(.large)

            Text("Fällig ist, was zu deiner Prüfung gehört und noch nie, zuletzt unsicher oder seit über einer Woche nicht gerechnet wurde. „Gemischt üben“ nimmt das zuerst.")
                .font(.footnote).foregroundStyle(Color.sumiMittel)
        }
    }

    private func zeile(_ art: Rechnen.Uebersicht.Art) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(art.titel).font(.body.weight(.medium)).foregroundStyle(Color.sumi)
                    if art.faellig {
                        Text("fällig").font(.caption.weight(.medium)).foregroundStyle(Color.sumiMittel)
                            .padding(.horizontal, 6).padding(.vertical, 1)
                            .overlay(Capsule().stroke(Color.sumiMittel, lineWidth: 1))
                    }
                }
                Text(art.beschreibung).font(.footnote).foregroundStyle(Color.sumiMittel).multilineTextAlignment(.leading)
                HStack(spacing: 6) {
                    // gefüllt = richtig, leer = falsch; der Satz daneben sagt dasselbe in Zahlen
                    HStack(spacing: 3) {
                        ForEach(Array(art.letzte.enumerated()), id: \.offset) { _, richtig in
                            Circle()
                                .fill(richtig == 1 ? Color.matcha : Color.clear)
                                .overlay(Circle().stroke(richtig == 1 ? Color.matcha : Color.beni, lineWidth: 1.5))
                                .frame(width: 8, height: 8)
                        }
                    }
                    .accessibilityHidden(true)
                    Text(art.stand).font(.caption).monospacedDigit().foregroundStyle(Color.sumiMittel)
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Color.sumiMittel).accessibilityHidden(true)
        }
        .padding(.vertical, 12)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
}
