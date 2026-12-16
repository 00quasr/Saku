import SwiftUI

/// Einstieg in den Bereich Themen (Reiter in Bereiche.swift): links die Gliederung mit der Suche, rechts die Notiz.
/// Auf dem iPhone fällt beides zu einem Stapel zusammen.
struct ThemenAnsicht: View {
    @Environment(Sitzung.self) private var sitzung
    @Environment(Wegweiser.self) private var wegweiser
    @Environment(\.horizontalSizeClass) private var breite
    @State private var auswahl: Notiz?
    /// Notizen, die über Verweise in einer Notiz geöffnet wurden.
    @State private var pfad: [Notiz] = []
    @State private var frage = ""
    @State private var spalten = NavigationSplitViewVisibility.all
    @State private var vorn = NavigationSplitViewColumn.sidebar

    var body: some View {
        NavigationSplitView(columnVisibility: $spalten, preferredCompactColumn: $vorn) {
            Group {
                if frage.trimmingCharacters(in: .whitespaces).isEmpty {
                    Laden { try await sitzung.hole("themen") as ThemenGliederung } inhalt: { gliederung in
                        ThemenGliederungListe(gliederung: gliederung, auswahl: $auswahl)
                    }
                } else {
                    ThemenSuche(frage: frage, auswahl: $auswahl)
                }
            }
            .background(Color.washi)
            // breit schwebt die Leiste der Bereiche über dem Kopf der Spalte: dort kein Titel und kein eigener Schalter
            .navigationTitle(breite == .compact ? "Themen" : "")
            .toolbar(removing: .sidebarToggle)
            .navigationSplitViewColumnWidth(min: 300, ideal: 360)
            // immer sichtbar: Im Stapel des iPhones läge das Suchfeld sonst versteckt über der Liste
            .searchable(text: $frage, placement: .navigationBarDrawer(displayMode: .always), prompt: "Thema, Begriff oder Aufgabe")
        } detail: {
            NavigationStack(path: $pfad) {
                Group {
                    if let auswahl {
                        NotizAnsicht(notiz: auswahl)
                    } else {
                        ContentUnavailableView("Wähle ein Thema", systemImage: "leaf",
                                               description: Text("Die Notiz zeigt, was du dazu wissen musst und wo es in den Prüfungen drankam."))
                            .background(Color.washi)
                    }
                }
                .navigationDestination(for: Notiz.self) { NotizAnsicht(notiz: $0) }
            }
        }
        // sonst läge die Gliederung auf dem iPad mini hochkant über der Notiz
        .navigationSplitViewStyle(.balanced)
        .onChange(of: auswahl) { pfad = [] }
        .onChange(of: wegweiser.ziel, initial: true) {
            // /niwa/?thema=16 aus der Suche, aus einem Inhalts-Dokument oder aus einem anderen Bereich
            guard let ziel = wegweiser.abholen(.themen), let notiz = Notiz(ziel: ziel) else { return }
            pfad = []
            auswahl = notiz
            vorn = .detail
        }
    }
}
