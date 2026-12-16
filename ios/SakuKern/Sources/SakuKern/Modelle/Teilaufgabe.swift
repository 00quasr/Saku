// Eine Teilaufgabe, wie Üben, Simulation und Mini-Test sie zeigen; der Server baut sie mit `teilaufgabe(t)` (api/keiko.py).
// Benutzen: `TeilaufgabeAnsicht(teilaufgabe: t)` zeigt Kontext und Aufgabe, darunter gehört `AntwortEingabe(antwort: t.antwort,
// wert: $wert)`. Steht der Kontext woanders (eigene Spalte, einmal über mehreren Teilaufgaben): `mitKontext: false`.

import Foundation

struct Teilaufgabe: Decodable, Equatable, Identifiable, Sendable {
    let id: Int
    /// „Sommer 2023 · Aufgabe 1 a“
    let kennung: String
    /// Fahrschul-Status für den `Statuspunkt`: neu, rot, gelb, gruen.
    let status: String
    let punkte: Double?
    /// „6 Punkte“
    let punkteText: String?
    /// Ausgangssituation der Prüfung und Einleitung der Aufgabe, zum Aufklappen.
    let kontextHtml: String?
    let aufgabeHtml: String?
    let antwort: Antwort
    /// Der Server kann die Eingabe selbst auswerten (anklickbar, Zahl, SQL mit Sandbox).
    let pruefbar: Bool
}
