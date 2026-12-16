import SwiftUI

/// Die Bereiche wie in der Web-Oberfläche. Breit (iPad) stehen alle in der Leiste oben oder der Seitenleiste; schmal
/// (iPhone) vier unten und der Rest unter „Mehr“. Jeder Bereich bringt seinen eigenen NavigationStack mit.
struct Bereiche: View {
    @State private var wegweiser = Wegweiser()
    @Environment(\.horizontalSizeClass) private var breite

    /// Diese vier stehen schmal unter „Mehr“.
    static let unterMehr: [Reiter] = [.lernpfad, .themen, .sensei, .einstellungen]
    private var schmal: Bool { breite == .compact }

    private enum Wahl: Hashable { case bereich(Reiter), mehr }

    private var wahl: Binding<Wahl> {
        Binding {
            schmal && (wegweiser.mehrListe || Self.unterMehr.contains(wegweiser.reiter)) ? .mehr : .bereich(wegweiser.reiter)
        } set: { neu in
            switch neu {
            case .bereich(let reiter):
                wegweiser.reiter = reiter
                wegweiser.mehrListe = false
            case .mehr:  // auch beim zweiten Tipp auf „Mehr“: zurück zur Liste
                wegweiser.mehrListe = true
            }
        }
    }

    var body: some View {
        TabView(selection: wahl) {
            ForEach(Reiter.allCases.filter { !schmal || !Self.unterMehr.contains($0) }, id: \.self) { reiter in
                Tab(value: Wahl.bereich(reiter)) {
                    reiter.ansicht
                } label: {
                    // der gewählte Bereich trägt sein Zeichen als Stempel in Zinnoberrot, wie in der Seitenleiste der Web-Oberfläche
                    Label { Text(reiter.titel) } icon: { reiter.zeichen(gewaehlt: wahl.wrappedValue == .bereich(reiter)) }
                }
            }
            if schmal {
                Tab("Mehr", systemImage: "ellipsis", value: Wahl.mehr) { Mehr() }
            }
        }
        .tabViewStyle(.sidebarAdaptable)
        .environment(wegweiser)
    }
}

/// Der fünfte Reiter auf dem iPhone: die Liste der übrigen Bereiche oder der gewählte Bereich. Nicht die „Mehr“-Liste von
/// iOS: die legt ihre eigene Navigationsleiste über die des Bereichs.
private struct Mehr: View {
    @Environment(Wegweiser.self) private var wegweiser

    var body: some View {
        if wegweiser.mehrListe || !Bereiche.unterMehr.contains(wegweiser.reiter) {
            NavigationStack {
                SakuSeite(titel: "Mehr") {
                    SakuKopf(bild: "willkommen", kanji: "咲", wort: "Saku", titel: "Mehr", schmal: true)
                    SakuGruppe {
                        ForEach(Bereiche.unterMehr, id: \.self) { reiter in
                            Button {
                                wegweiser.reiter = reiter
                                wegweiser.mehrListe = false
                            } label: {
                                SakuZeile(reiter.titel, text: reiter.satz) {
                                    reiter.zeichen().resizable().scaledToFit()
                                        .foregroundStyle(Color.sumi)
                                        .frame(width: 20, height: 20)
                                        .frame(width: 32, height: 32)
                                        .background(Color.washi, in: RoundedRectangle(cornerRadius: SakuMass.radius))
                                        .overlay(RoundedRectangle(cornerRadius: SakuMass.radius).strokeBorder(Color.linie, lineWidth: 1))
                                        .accessibilityHidden(true)
                                }
                            }
                            .buttonStyle(.zeile)
                        }
                    }
                    Text("Ein zweiter Tipp auf „Mehr“ bringt dich hierher zurück.").kleinGedaempft()
                }
            }
        } else {
            wegweiser.reiter.ansicht
        }
    }
}

extension Reiter {
    var titel: String {
        switch self {
        case .heute: "Heute"
        case .ueben: "Üben"
        case .rechnen: "Rechnen"
        case .pruefung: "Prüfung"
        case .lernpfad: "Lernpfad"
        case .themen: "Themen"
        case .sensei: "Sensei"
        case .einstellungen: "Einstellungen"
        }
    }

    /// Das Kanji des Bereichs (今 稽 算 試 道 庭 先) als Vorlagenbild aus den Umrissen der Titelschrift, gewählt als Stempel;
    /// Einstellungen behalten ein schlichtes Symbol. Das deutsche Wort steht immer daneben oder darunter.
    func zeichen(gewaehlt: Bool = false) -> Image {
        self == .einstellungen ? Image(systemName: "gearshape") : Image("zeichen-\(rawValue)\(gewaehlt ? "-aktiv" : "")")
    }

    /// Ein Satz für die Liste unter „Mehr“.
    var satz: String {
        switch self {
        case .lernpfad: "Stationen in sinnvoller Reihenfolge, mit Mini-Test."
        case .themen: "Alle Themen mit Lernstand, Wissensseiten und Suche."
        case .sensei: "Frag den Tutor zu Aufgaben und Themen."
        case .einstellungen: "Prüfungstermin, Umfang, Farbschema, Abmelden."
        default: ""
        }
    }

    @MainActor @ViewBuilder var ansicht: some View {
        switch self {
        case .heute: HeuteAnsicht()
        case .ueben: UebenAnsicht()
        case .rechnen: RechnenAnsicht()
        case .pruefung: PruefungAnsicht()
        case .lernpfad: LernpfadAnsicht()
        case .themen: ThemenAnsicht()
        case .sensei: SenseiAnsicht()
        case .einstellungen: EinstellungenAnsicht()
        }
    }
}
