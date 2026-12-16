// Kontext (Ausgangssituation, Einleitung) und Aufgabe einer Teilaufgabe (Modelle/Teilaufgabe.swift), für Üben, Simulation
// und Mini-Test. Benutzen: in eine ScrollView legen, darunter `AntwortEingabe(antwort: teilaufgabe.antwort, wert: $wert)`;
// `mitKontext: false`, wenn der Kontext woanders steht (eigene Spalte, einmal über mehreren Teilaufgaben).

import SwiftUI

struct TeilaufgabeAnsicht: View {
    let teilaufgabe: Teilaufgabe
    var mitKontext = true

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if mitKontext, let kontext = teilaufgabe.kontextHtml { InhaltAnsicht(html: kontext) }
            if let aufgabe = teilaufgabe.aufgabeHtml { InhaltAnsicht(html: aufgabe) }
        }
    }
}
