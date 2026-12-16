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
        SakuSeite {
            if let fehler {
                SakuHinweis(fehler, art: .fehler)
            } else if let ergebnis {
                if let hinweis = ergebnis.hinweis { SakuHinweis(hinweis) }
                ForEach(ergebnis.gruppen) { gruppe in
                    SakuAbschnitt(gruppe.titel) {
                        SakuGruppe {
                            ForEach(gruppe.treffer) { treffer in
                                Button {
                                    if let notiz = Notiz(pfad: treffer.ziel) { auswahl = notiz } else { wegweiser.oeffne(treffer.ziel) }
                                } label: {
                                    SakuZeile(treffer.titel, text: treffer.untertitel) { zeichen(treffer) }
                                }
                                .buttonStyle(.zeile)
                            }
                        }
                    }
                    .padding(.top, 8)
                }
            } else {
                ProgressView().tint(Color.sumiMittel).frame(maxWidth: .infinity).padding(.top, SakuMass.abschnitt)
            }
        }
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

    /// Vor dem Treffer: der Status einer Teilaufgabe, sonst ein schlichtes Symbol für die Art.
    @ViewBuilder private func zeichen(_ treffer: Suchtreffer) -> some View {
        if let status = treffer.status {
            Statuspunkt(status: status).frame(width: 32)
        } else {
            Image(systemName: Self.symbole[treffer.art] ?? "arrow.right")
                .foregroundStyle(Color.sumiMittel).frame(width: 32).accessibilityHidden(true)
        }
    }

    private static let symbole = ["thema": "leaf", "begriff": "character.book.closed", "befehl": "arrow.right.circle", "seite": "doc.text"]
}
