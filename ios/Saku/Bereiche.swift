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
                Tab(reiter.titel, systemImage: reiter.symbol, value: Wahl.bereich(reiter)) { reiter.ansicht }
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
                List(Bereiche.unterMehr, id: \.self) { reiter in
                    Button {
                        wegweiser.reiter = reiter
                        wegweiser.mehrListe = false
                    } label: {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(reiter.titel).foregroundStyle(Color.sumi)
                                Text(reiter.satz).font(.footnote).foregroundStyle(Color.sumiMittel)
                            }
                        } icon: {
                            Image(systemName: reiter.symbol)
                        }
                        .frame(minHeight: 44)
                    }
                }
                .scrollContentBackground(.hidden)
                .background(Color.washi)
                .navigationTitle("Mehr")
                .safeAreaInset(edge: .bottom) {
                    Text("Ein zweiter Tipp auf „Mehr“ bringt dich hierher zurück.").font(.footnote).foregroundStyle(Color.sumiMittel).padding()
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

    var symbol: String {
        switch self {
        case .heute: "sun.max"
        case .ueben: "rectangle.stack"
        case .rechnen: "function"
        case .pruefung: "timer"
        case .lernpfad: "point.topleft.down.to.point.bottomright.curvepath"
        case .themen: "leaf"
        case .sensei: "bubble.left.and.text.bubble.right"
        case .einstellungen: "gearshape"
        }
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
