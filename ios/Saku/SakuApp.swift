import SwiftUI

@main
struct SakuApp: App {
    @State private var sitzung = Sitzung()

    var body: some Scene {
        WindowGroup {
            Start()
                .environment(sitzung)
                .preferredColorScheme(sitzung.farbschema)
                .tint(Color.shu)
        }
    }
}

/// Anmeldung oder die Bereiche, je nach Stand der Sitzung.
struct Start: View {
    @Environment(Sitzung.self) private var sitzung

    var body: some View {
        switch sitzung.zustand {
        case .pruefen:
            ProgressView().task { await sitzung.starten() }
        case .abgemeldet:
            AnmeldenAnsicht()
        case .angemeldet:
            Bereiche()
        }
    }
}
