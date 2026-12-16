import SwiftUI
import WebKit

/// Zeigt ein Inhalts-Dokument des Servers (Felder, die auf `_html` enden): Aufgaben, Lösungshinweise, Rechenwege, mit
/// Tabellen, Code, Formeln und Bildern wie im Browser. So hoch wie ihr Inhalt, scrollt nicht selbst: in eine ScrollView legen.
/// Angetippte Links auf Seiten von Saku (z. B. `[T123]` auf eine Teilaufgabe) öffnen den passenden Bereich; `verweis` kann
/// das übernehmen (true: erledigt). Andere Adressen öffnet die App nicht.
struct InhaltAnsicht: View {
    let html: String
    var verweis: (URL) -> Bool = { _ in false }
    @Environment(Sitzung.self) private var sitzung
    @Environment(Wegweiser.self) private var wegweiser
    @State private var hoehe: CGFloat = 1

    var body: some View {
        Netzansicht(html: html, basis: sitzung.server, hoehe: $hoehe) { url in
            if !verweis(url), let ziel = Ziel(url: url, server: sitzung.server) { wegweiser.oeffne(ziel) }
        }
        .frame(height: hoehe)
    }
}

private struct Netzansicht: UIViewRepresentable {
    let html: String
    let basis: URL?
    @Binding var hoehe: CGFloat
    let verweis: (URL) -> Void

    func makeCoordinator() -> Koordinator { Koordinator(self) }

    func makeUIView(context: Context) -> WKWebView {
        let einstellung = WKWebViewConfiguration()
        // Höhe melden, sobald sich der Inhalt ändert: Bilder, Formeln, aufgeklappte Abschnitte
        let melden = "new ResizeObserver(() => webkit.messageHandlers.hoehe.postMessage(document.body.scrollHeight)).observe(document.body);"
        einstellung.userContentController.addUserScript(WKUserScript(source: melden, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        einstellung.userContentController.add(context.coordinator, name: "hoehe")
        let ansicht = WKWebView(frame: .zero, configuration: einstellung)
        ansicht.isOpaque = false
        ansicht.backgroundColor = .clear
        ansicht.scrollView.backgroundColor = .clear
        ansicht.scrollView.isScrollEnabled = false
        ansicht.navigationDelegate = context.coordinator
        return ansicht
    }

    func updateUIView(_ ansicht: WKWebView, context: Context) {
        context.coordinator.eltern = self
        guard context.coordinator.geladen != html else { return }
        context.coordinator.geladen = html
        ansicht.loadHTMLString(html, baseURL: basis)
    }

    static func dismantleUIView(_ ansicht: WKWebView, coordinator: Koordinator) {
        // der Controller hält den Koordinator fest, sonst bliebe die Ansicht im Speicher
        ansicht.configuration.userContentController.removeScriptMessageHandler(forName: "hoehe")
    }

    final class Koordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        var eltern: Netzansicht
        var geladen: String?

        init(_ eltern: Netzansicht) { self.eltern = eltern }

        func userContentController(_ controller: WKUserContentController, didReceive nachricht: WKScriptMessage) {
            guard let hoehe = nachricht.body as? Double, hoehe > 0, abs(eltern.hoehe - hoehe) > 0.5 else { return }
            DispatchQueue.main.async { self.eltern.hoehe = hoehe }
        }

        func webView(_ ansicht: WKWebView, decidePolicyFor aktion: WKNavigationAction) async -> WKNavigationActionPolicy {
            guard aktion.navigationType == .linkActivated, let url = aktion.request.url else { return .allow }
            eltern.verweis(url)
            return .cancel
        }
    }
}
