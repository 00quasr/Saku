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
            SakuSeite(titel: "Formelsammlung") {
                SakuKopf(bild: "keiko", kanji: "算", wort: "Rechnen", titel: "Formelsammlung", schmal: true)
                if gruppen.isEmpty {
                    SakuLeer("Keine Formel gefunden.", text: "Versuch ein anderes Wort, zum Beispiel Subnetz, Entropie oder RAID.")
                }
                ForEach(gruppen) { gruppe in
                    SakuAbschnitt(gruppe.name) {
                        SakuGruppe {
                            ForEach(gruppe.karten) { karte in
                                NavigationLink(value: RechnenSeite.formel(karte)) { SakuZeile(karte.titel) }.buttonStyle(.zeile)
                            }
                        }
                    }
                    .padding(.top, 8)
                }
            }
            .scrollDismissesKeyboard(.interactively)
        }
        // immer zu sehen wie in Themen: sonst erscheint das Suchfeld erst beim Herunterziehen
        .searchable(text: $suche, placement: .navigationBarDrawer(displayMode: .always), prompt: "Formel suchen")
        .autocorrectionDisabled()
        .navigationTitle("Formelsammlung")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Eine Karte der Formelsammlung: Formeln, Merksätze und ein Mini-Beispiel, darunter der Weg zur Aufgabe.
struct FormelkarteAnsicht: View {
    let karte: Rechnen.Formelsammlung.Karte

    var body: some View {
        SakuSeite(titel: karte.titel) {
            SakuKopf(bild: "keiko", kanji: "算", wort: "Formeln", titel: karte.titel, schmal: true)
            if let html = karte.formelnHtml { InhaltAnsicht(html: html) }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            SakuLeiste {
                NavigationLink(value: RechnenSeite.aufgabe(art: karte.art, seed: nil)) {
                    Text("Aufgabe dazu rechnen").frame(maxWidth: .infinity)
                }
                .buttonStyle(SakuKnopf(gefuellt: true))
            }
        }
    }
}
