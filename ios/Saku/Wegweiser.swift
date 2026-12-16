import SwiftUI

/// Wechsel zwischen den Bereichen: welcher Reiter offen ist und welches Ziel er als Nächstes zeigen soll.
/// Öffnen: `wegweiser.oeffne("/keiko/?thema=12")` mit der Adresse der Web-Oberfläche, wie der Server sie liefert.
/// Im Bereich: `.onChange(of: wegweiser.ziel, initial: true) { if let ziel = wegweiser.abholen(.ueben) { … } }`
@MainActor @Observable
final class Wegweiser {
    var reiter = Reiter.heute
    /// Nur schmal (iPhone): der Reiter „Mehr“ zeigt seine Liste statt des zuletzt gewählten Bereichs.
    var mehrListe = false
    /// Wartet, bis der Bereich es abholt.
    private(set) var ziel: Ziel?

    func oeffne(_ pfad: String) {
        if let ziel = Ziel(pfad: pfad) { oeffne(ziel) }
    }

    func oeffne(_ ziel: Ziel) {
        self.ziel = ziel
        reiter = ziel.reiter
        mehrListe = false
    }

    /// Das wartende Ziel, wenn es diesem Bereich gehört; danach ist es weg.
    func abholen(_ reiter: Reiter) -> Ziel? {
        guard let ziel, ziel.reiter == reiter else { return nil }
        self.ziel = nil
        return ziel
    }
}
