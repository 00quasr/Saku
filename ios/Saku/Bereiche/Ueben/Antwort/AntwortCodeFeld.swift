import SwiftUI
import UIKit

/// Eingabe für Code und SQL: Festbreite, ohne Autokorrektur und Großschreibung, und ohne typografische Anführungszeichen
/// und Gedankenstriche. Die lassen sich in SwiftUI nicht abschalten, und SQLite versteht ’ und – nicht.
/// Scrollt selbst: eine feste Höhe geben (`.frame(height:)`).
struct AntwortCodeFeld: UIViewRepresentable {
    @Binding var text: String
    /// Für VoiceOver: „Deine SQL-Anweisung“.
    let titel: String
    /// Die Schreibmarke steht im Feld: für den Fokusring darum.
    @Binding var fokus: Bool

    func makeCoordinator() -> Koordinator { Koordinator(self) }

    func makeUIView(context: Context) -> UITextView {
        let feld = UITextView()
        feld.delegate = context.coordinator
        feld.font = UIFontMetrics(forTextStyle: .callout).scaledFont(for: .monospacedSystemFont(ofSize: 15, weight: .regular))
        feld.adjustsFontForContentSizeCategory = true
        feld.backgroundColor = .clear
        feld.textColor = UIColor(Color.sumi)
        feld.textContainer.lineFragmentPadding = 0  // bündig mit den anderen Eingabefeldern
        feld.autocorrectionType = .no
        feld.autocapitalizationType = .none
        feld.spellCheckingType = .no
        feld.smartQuotesType = .no
        feld.smartDashesType = .no
        feld.smartInsertDeleteType = .no
        feld.keyboardDismissMode = .interactive
        feld.accessibilityLabel = titel
        return feld
    }

    func updateUIView(_ feld: UITextView, context: Context) {
        context.coordinator.eltern = self
        // nur bei Änderungen von außen (neue Karte, Vorlage): sonst spränge die Schreibmarke beim Tippen ans Ende
        if feld.text != text { feld.text = text }
    }

    final class Koordinator: NSObject, UITextViewDelegate {
        var eltern: AntwortCodeFeld

        init(_ eltern: AntwortCodeFeld) { self.eltern = eltern }

        func textViewDidChange(_ feld: UITextView) {
            eltern.text = feld.text
        }

        func textViewDidBeginEditing(_ feld: UITextView) {
            eltern.fokus = true
        }

        func textViewDidEndEditing(_ feld: UITextView) {
            eltern.fokus = false
        }
    }
}
