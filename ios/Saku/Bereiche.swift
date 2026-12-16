import SwiftUI

/// Die Bereiche wie in der Web-Oberfläche: auf dem iPhone als Leiste unten (ab dem fünften unter „Mehr“),
/// auf dem iPad als Leiste oben oder Seitenleiste. Jeder Bereich bringt seinen eigenen NavigationStack mit.
struct Bereiche: View {
    @State private var wegweiser = Wegweiser()

    var body: some View {
        TabView(selection: $wegweiser.reiter) {
            Tab("Heute", systemImage: "sun.max", value: Reiter.heute) { HeuteAnsicht() }
            Tab("Üben", systemImage: "rectangle.stack", value: Reiter.ueben) { UebenAnsicht() }
            Tab("Rechnen", systemImage: "function", value: Reiter.rechnen) { RechnenAnsicht() }
            Tab("Prüfung", systemImage: "timer", value: Reiter.pruefung) { PruefungAnsicht() }
            Tab("Lernpfad", systemImage: "point.topleft.down.to.point.bottomright.curvepath", value: Reiter.lernpfad) { LernpfadAnsicht() }
            Tab("Themen", systemImage: "leaf", value: Reiter.themen) { ThemenAnsicht() }
            Tab("Sensei", systemImage: "bubble.left.and.text.bubble.right", value: Reiter.sensei) { SenseiAnsicht() }
            Tab("Einstellungen", systemImage: "gearshape", value: Reiter.einstellungen) { EinstellungenAnsicht() }
        }
        .tabViewStyle(.sidebarAdaptable)
        .environment(wegweiser)
    }
}
