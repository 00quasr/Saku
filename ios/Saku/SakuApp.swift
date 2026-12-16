import SwiftUI

@main
struct SakuApp: App {
    @State private var sitzung = Sitzung()
    /// Das zuletzt bekannte Farbschema gilt, bis der Server beim Start geantwortet hat: so springt nichts um.
    @AppStorage("farbschema") private var gemerkt = "dunkel"

    init() {
        SakuSchrift.einrichten()
    }

    var body: some Scene {
        WindowGroup {
            Start()
                .environment(sitzung)
                .preferredColorScheme(farbschema)
                // Bedienelemente in Tusche; Zinnoberrot setzt jede Stelle bewusst selbst (docs/DESIGN.md)
                .tint(Color.sumi)
                .onChange(of: sitzung.stand?.farbschema) { _, neu in
                    if let neu { gemerkt = neu }
                }
        }
    }

    private var farbschema: ColorScheme? {
        switch sitzung.stand?.farbschema ?? gemerkt {
        case "hell": .light
        case "system": nil
        default: .dark
        }
    }
}

/// Anmeldung oder die Bereiche, je nach Stand der Sitzung.
struct Start: View {
    @Environment(Sitzung.self) private var sitzung

    var body: some View {
        switch sitzung.zustand {
        case .pruefen:
            SakuStartbild().task { await sitzung.starten() }
        case .abgemeldet:
            AnmeldenAnsicht()
        case .angemeldet:
            Bereiche()
        }
    }
}

/// Wie der Startbildschirm (Info.plist): Papier und 咲 in der Mitte, solange die App den Server fragt.
struct SakuStartbild: View {
    var body: some View {
        ZStack {
            Color.washi
            Image("Start").accessibilityLabel("Saku")
        }
        .ignoresSafeArea()
    }
}
