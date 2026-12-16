import SwiftUI

/// Eine Antwort von Sensei: die Anfrage stellen, den Strom lesen, am Ende das Dokument. Für das Gespräch und die Hilfe an
/// der Karte in Üben. Sensei kostet Geld: Nur `fragen` ruft ihn auf, und nach einem Fehler oder Abbruch beginnt nichts von
/// selbst neu.
@MainActor @Observable
final class SenseiAntwort {
    /// Titel, Kennzeichen und Hinweis der Sprechblase; bei „Prüfen“ die Bewertung.
    private(set) var kopf: SenseiAnfrage?
    /// Der bisherige Text, solange Sensei schreibt (Markdown, wie er kommt).
    private(set) var text = ""
    /// Die fertige Antwort als Dokument.
    private(set) var html: String?
    /// Ein Satz statt oder nach der Antwort: vom Server, wenn Sensei nicht antworten kann, sonst warum der Strom endete.
    private(set) var meldung: String?
    private(set) var laeuft = false
    @ObservationIgnored private var aufgabe: Task<Void, Never>?

    init() {}

    // Die Ansicht ist verworfen (nächste Karte, zurück zu „Mehr“): Verbindung schließen, dann hört der Server auf zu schreiben
    deinit { aufgabe?.cancel() }

    /// Eine Antwort aus dem Verlauf, wie der Server sie aufbewahrt hat.
    init(_ nachricht: SenseiNachricht) {
        text = nachricht.text
        html = nachricht.antwortHtml
    }

    /// Es gibt etwas zu zeigen: Sensei wurde gefragt.
    var begonnen: Bool { laeuft || kopf != nil || meldung != nil }

    /// `modus` wie im Web: tipp, erklaeren, pruefen, variante, thema, chat. Eine neue Frage ersetzt die vorige Antwort.
    func fragen(_ sitzung: Sitzung, modus: String, _ frage: SenseiFrage) {
        guard !laeuft else { return }
        (kopf, text, html, meldung, laeuft) = (nil, "", nil, nil, true)
        // weak: Die Aufgabe hält die Antwort nicht fest, sonst liefe sie weiter, wenn niemand mehr mitliest (deinit)
        aufgabe = Task { [weak self] in
            do {
                let anfrage: SenseiAnfrage = try await sitzung.sende("sensei/\(modus)", frage)
                self?.kopf = anfrage
                // „Prüfen“ antwortet gleich mit der Bewertung, alles andere strömt
                if let kennung = anfrage.anfrage, let api = sitzung.api {
                    for try await ereignis in api.strom("sensei/stream/\(kennung)") {
                        guard let self else { return }
                        self.nimm(ereignis)
                    }
                }
                self?.beenden(nil)
            } catch {
                self?.beenden(error)
            }
        }
    }

    /// Schließt die Verbindung; was Sensei bis dahin geschrieben hat, bleibt stehen und beim Server im Verlauf.
    func abbrechen() {
        aufgabe?.cancel()
    }

    private func nimm(_ ereignis: StromEreignis) {
        switch SenseiEreignis(ereignis) {
        case .delta(let bisher): text = bisher
        case .fertig(let dokument): html = dokument
        case .fehler(let satz): meldung = satz
        case nil: break
        }
    }

    private func beenden(_ fehler: Error?) {
        laeuft = false
        if Task.isCancelled || fehler.map(abgebrochen) == true {
            meldung = "Abgebrochen."
        } else if let fehler {
            meldung = fehlertext(fehler)
        } else if kopf?.anfrage != nil, html == nil, meldung == nil {
            meldung = "Die Verbindung ist abgerissen, bevor Sensei fertig war."
        }
    }
}
