import SwiftUI

/// Treffer der Suche an der Stelle der Gliederung: Themen und Begriffe öffnen ihre Notiz gleich hier, alles andere den
/// passenden Bereich. Rangfolge und Gruppen kommen vom Server.
struct ThemenSuche: View {
    let frage: String
    @Binding var auswahl: Notiz?
    @Environment(Sitzung.self) private var sitzung
    @Environment(Wegweiser.self) private var wegweiser
    @State private var ergebnis: Suchergebnis?
    @State private var fehler: String?

    var body: some View {
        List(selection: $auswahl) {
            if let fehler {
                Text(fehler).foregroundStyle(Color.sumiMittel).listRowBackground(Color.washiHell)
            } else if let ergebnis {
                if let hinweis = ergebnis.hinweis {
                    Text(hinweis).foregroundStyle(Color.sumiMittel).listRowBackground(Color.washiHell)
                }
                ForEach(ergebnis.gruppen) { gruppe in
                    Section {
                        ForEach(gruppe.treffer) { treffer in
                            if let notiz = Notiz(pfad: treffer.ziel) {
                                NavigationLink(value: notiz) { zeile(treffer) }
                                    .listRowBackground(auswahl == notiz ? Color.linie : Color.washiHell)
                            } else {
                                Button { wegweiser.oeffne(treffer.ziel) } label: { zeile(treffer) }
                                    .listRowBackground(Color.washiHell)
                            }
                        }
                    } header: {
                        Text(gruppe.titel).etikett()
                    }
                }
            } else {
                ProgressView().frame(maxWidth: .infinity).listRowBackground(Color.clear)
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .task(id: frage) {
            // Entprellen: erst suchen, wenn kurz nichts getippt wurde. Jede neue Eingabe bricht diese Aufgabe ab,
            // die Wartezeit ebenso wie eine laufende Anfrage.
            do {
                try await Task.sleep(for: .milliseconds(250))
                let neu: Suchergebnis = try await sitzung.hole("suche", ["q": frage])
                ergebnis = neu
                fehler = nil
            } catch {
                if !abgebrochen(error) { fehler = fehlertext(error) }
            }
        }
    }

    private func zeile(_ treffer: Suchtreffer) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(treffer.titel).foregroundStyle(Color.sumi)
                if let untertitel = treffer.untertitel {
                    Text(untertitel).font(.footnote).foregroundStyle(Color.sumiMittel).lineLimit(2)
                }
            }
        } icon: {
            if let status = treffer.status {
                Statuspunkt(status: status)
            } else {
                Image(systemName: Self.zeichen[treffer.art] ?? "arrow.right").foregroundStyle(Color.sumiMittel)
            }
        }
        .padding(.vertical, 2)
    }

    private static let zeichen = ["thema": "leaf", "begriff": "character.book.closed", "befehl": "arrow.right.circle", "seite": "doc.text"]
}
