import SwiftUI

/// Formelsammlung aller Rechenarten, gruppiert wie die Übersicht; die Suche geht über Titel und Text der Karten.
struct FormelsammlungAnsicht: View {
    @Environment(Sitzung.self) private var sitzung
    @State private var suche = ""

    var body: some View {
        Laden {
            try await sitzung.hole("rechnen/formeln") as Rechnen.Formelsammlung
        } inhalt: { sammlung in
            let gruppen = sammlung.gefiltert(suche)
            List(gruppen) { gruppe in
                Section(gruppe.name) {
                    ForEach(gruppe.karten) { karte in
                        NavigationLink(karte.titel, value: RechnenSeite.formel(karte))
                    }
                    .listRowBackground(Color.washiHell)
                }
            }
            .scrollContentBackground(.hidden)
            .overlay {
                if gruppen.isEmpty {
                    ContentUnavailableView("Keine Formel gefunden", systemImage: "magnifyingglass",
                                           description: Text("Versuch ein anderes Wort, zum Beispiel Subnetz, Entropie oder RAID."))
                }
            }
        }
        .background(Color.washi)
        .searchable(text: $suche, prompt: "Formel suchen")
        .autocorrectionDisabled()
        .navigationTitle("Formelsammlung")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Eine Karte der Formelsammlung: Formeln, Merksätze und ein Mini-Beispiel, darunter der Weg zur Aufgabe.
struct FormelkarteAnsicht: View {
    let karte: Rechnen.Formelsammlung.Karte

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if let html = karte.formelnHtml { InhaltAnsicht(html: html) }
                NavigationLink(value: RechnenSeite.aufgabe(art: karte.art, seed: nil)) {
                    Label("Aufgabe dazu rechnen", systemImage: "function").frame(maxWidth: .infinity)
                }
                .buttonStyle(SakuKnopf(gefuellt: true))
                .controlSize(.large)
            }
            .padding(16)
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
        }
        .background(Color.washi)
        .navigationTitle(karte.titel)
        .navigationBarTitleDisplayMode(.inline)
    }
}
