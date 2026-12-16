import SwiftUI
import UIKit

/// Die Eingabefelder einer Rechenaufgabe, nativ: Eingabetabelle (Wertetabelle, Array), Editor für SQL und Pseudocode,
/// sonst je Feld Beschriftung, Eingabe mit passender Tastatur und Einheit. Nach dem Prüfen (`ergebnis`) sind sie gesperrt
/// und zeigen Zeichen, Wort und Farbe, bei falschen die Lösung und den Denkfehler. Geprüft wird auf dem Server.
struct RechenfelderAnsicht: View {
    let aufgabe: Rechnen.Aufgabe
    @Binding var eingaben: [String: String]
    var ergebnis: [Rechnen.Feldergebnis]?
    var fokus: FocusState<String?>.Binding
    /// Unterscheidet die Felder mehrerer Aufgaben auf einem Bildschirm (Sprint).
    var praefix = ""
    /// ↵ im letzten Feld.
    var fertig: () -> Void = {}

    /// Feste Breiten der Tabellenzellen wachsen mit der Textgröße.
    @ScaledMetric(relativeTo: .body) private var mass: CGFloat = 1

    private typealias Feld = Rechnen.Aufgabe.Feld

    private var gesperrt: Bool { ergebnis != nil }
    private var inTabelle: Set<String> { Set(aufgabe.tabelle?.zeilen.joined().compactMap(\.feld) ?? []) }
    /// Felder mit Tastatur, in der Reihenfolge für ↵.
    private var tippfelder: [Feld] { aufgabe.felder.filter { $0.optionen.isEmpty && !istEditor($0) } }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let tabelle = aufgabe.tabelle { self.tabelle(tabelle) }
            ForEach(aufgabe.felder.filter { !inTabelle.contains($0.name) }) { feld in
                if istEditor(feld) { editor(feld) } else { zeile(feld) }
            }
        }
    }

    private func istEditor(_ feld: Feld) -> Bool { feld.typ == "sql" || feld.typ == "code" }
    private func rueckmeldung(_ feld: Feld) -> Rechnen.Feldergebnis? { ergebnis?.first { $0.name == feld.name } }
    private func bindung(_ feld: Feld) -> Binding<String> {
        Binding(get: { eingaben[feld.name] ?? "" }, set: { eingaben[feld.name] = $0 })
    }

    /// Rahmen und Fläche eines Felds: neutral, nach dem Prüfen grün oder rot (dazu immer ein Zeichen).
    private func rahmen(_ r: Rechnen.Feldergebnis?) -> some View {
        let farbe = r.map { $0.richtig ? Color.matcha : Color.beni }
        return RoundedRectangle(cornerRadius: 6)
            .fill(farbe?.opacity(0.08) ?? Color.washiHell)
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(farbe ?? Color.linie, lineWidth: 1))
    }

    // MARK: Feld mit Beschriftung

    private func zeile(_ feld: Feld) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(feld.label).font(.subheadline).foregroundStyle(Color.sumiMittel).accessibilityHidden(true)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if feld.optionen.isEmpty { eingabe(feld) } else { auswahl(feld) }
                if !feld.einheit.isEmpty { Text(feld.einheit).foregroundStyle(Color.sumiMittel).accessibilityHidden(true) }
            }
            if let r = rueckmeldung(feld) { marke(r, einheit: feld.einheit) }
        }
    }

    private func eingabe(_ feld: Feld, zeichen: Bool = false) -> some View {
        let r = rueckmeldung(feld)
        let letztes = tippfelder.last?.name == feld.name
        return TextField(feld.platzhalter ?? "", text: bindung(feld))
            .font(["ip", "ipv6", "binaer", "hex", "liste", "pfad"].contains(feld.typ) ? .code : .body.monospacedDigit())
            .keyboardType(tastatur(feld.typ))
            .textInputAutocapitalization(feld.typ == "hex" || feld.typ == "pfad" ? .characters : .never)
            .autocorrectionDisabled()
            .focused(fokus, equals: praefix + feld.name)
            .submitLabel(letztes ? .done : .next)
            .onSubmit { weiter(nach: feld) }
            .disabled(gesperrt)
            .padding(.leading, 12)
            .padding(.trailing, zeichen && r != nil ? 30 : 12)
            .frame(minHeight: 44)
            .background(rahmen(r))
            .overlay(alignment: .trailing) {
                if zeichen, let r {
                    Image(systemName: r.richtig ? "checkmark" : "xmark")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(r.richtig ? Color.matcha : Color.beni)
                        .padding(.trailing, 10)
                        .accessibilityLabel(r.richtig ? "richtig" : "falsch")
                }
            }
            // gleiche Beschriftung, andere Einheit (Dauer in s und in min): vorgelesen wird beides
            .accessibilityLabel(feld.einheit.isEmpty ? feld.label : "\(feld.label) in \(feld.einheit)")
    }

    /// Ziffern mit Komma, Punkt, Minus und Doppelpunkt (Dezimalzahlen, negative Werte, IP, Datum, Verhältnis); ↵ springt weiter.
    private func tastatur(_ typ: String) -> UIKeyboardType {
        switch typ {
        case "zahl", "ip", "liste", "datum", "verhaeltnis", "binaer": .numbersAndPunctuation
        case "hex", "ipv6", "pfad": .asciiCapable
        default: .default
        }
    }

    private func weiter(nach feld: Feld) {
        let felder = tippfelder
        if let stelle = felder.firstIndex(where: { $0.name == feld.name }), stelle + 1 < felder.count {
            fokus.wrappedValue = praefix + felder[stelle + 1].name
        } else {
            fertig()
        }
    }

    private func auswahl(_ feld: Feld) -> some View {
        let wert = eingaben[feld.name] ?? ""
        return Menu {
            Picker(feld.label, selection: bindung(feld)) {
                Text("Keine Auswahl").tag("")
                ForEach(feld.optionen, id: \.self) { Text($0).tag($0) }
            }
        } label: {
            HStack {
                Text(wert.isEmpty ? "Bitte wählen" : wert)
                    .foregroundStyle(wert.isEmpty ? Color.sumiMittel : Color.sumi)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                Image(systemName: "chevron.up.chevron.down").font(.footnote).foregroundStyle(Color.sumiMittel)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(minHeight: 44)
            .background(rahmen(rueckmeldung(feld)))
        }
        .disabled(gesperrt)
        .accessibilityLabel(feld.label)
        .accessibilityValue(wert.isEmpty ? "Keine Auswahl" : wert)
    }

    /// Richtig oder falsch als Zeichen und Wort; bei falsch die Lösung und der typische Denkfehler dazu.
    @ViewBuilder
    private func marke(_ r: Rechnen.Feldergebnis, einheit: String = "") -> some View {
        if r.richtig {
            Label("Richtig", systemImage: "checkmark").font(.subheadline.weight(.semibold)).foregroundStyle(Color.matcha)
        } else {
            VStack(alignment: .leading, spacing: 2) {
                Label("Falsch", systemImage: "xmark").font(.subheadline.weight(.semibold)).foregroundStyle(Color.beni)
                if let loesung = r.loesung {
                    Text("richtig: \(Text(loesung).font(.code).fontWeight(.semibold)) \(einheit)").font(.subheadline)
                }
                if let hinweis = r.denkfehler {
                    Text(hinweis).font(.footnote).foregroundStyle(Color.sumiMittel)
                }
            }
        }
    }

    // MARK: Eingabetabelle

    private func tabelle(_ tabelle: Rechnen.Aufgabe.Tabelle) -> some View {
        let felder = Dictionary(aufgabe.felder.map { ($0.name, $0) }, uniquingKeysWith: { erstes, _ in erstes })
        return ScrollView(.horizontal) {
            Grid(alignment: .topLeading, horizontalSpacing: 8, verticalSpacing: 8) {
                GridRow {
                    ForEach(Array(tabelle.kopf.enumerated()), id: \.offset) { _, titel in Text(titel).etikett() }
                }
                ForEach(Array(tabelle.zeilen.enumerated()), id: \.offset) { _, zeile in
                    GridRow {
                        ForEach(Array(zeile.enumerated()), id: \.offset) { _, zelle in
                            if let feld = zelle.feld.flatMap({ felder[$0] }) {
                                self.zelle(feld)
                            } else {
                                Text(zelle.text ?? "").font(.subheadline).frame(minHeight: 44)
                            }
                        }
                    }
                }
            }
            .padding(.bottom, 8)  // Platz für den Rollbalken
        }
    }

    /// Zelle mit Eingabe; unter einer falschen steht der richtige Wert.
    private func zelle(_ feld: Feld) -> some View {
        let breite: CGFloat = feld.typ == "ip" ? 176 : feld.typ == "zahl" ? 88 : 136
        return VStack(alignment: .leading, spacing: 2) {
            eingabe(feld, zeichen: true)
            if let r = rueckmeldung(feld), !r.richtig, let loesung = r.loesung {
                Text(loesung).font(.caption.monospaced()).foregroundStyle(Color.sumiMittel).accessibilityLabel("richtig: \(loesung)")
            }
        }
        .frame(width: breite * mass, alignment: .leading)
    }

    // MARK: SQL und Pseudocode

    private func editor(_ feld: Feld) -> some View {
        let leer = (eingaben[feld.name] ?? "").isEmpty
        return VStack(alignment: .leading, spacing: 8) {
            Text(feld.label).etikett()
            Codefeld(text: bindung(feld), beschriftung: feld.label, gesperrt: gesperrt)
                .frame(height: (feld.typ == "code" ? 280 : 180) * mass)
                .overlay(alignment: .topLeading) {
                    if leer, let platzhalter = feld.platzhalter {
                        Text(platzhalter).font(.code).foregroundStyle(Color.sumiMittel)
                            .padding(.horizontal, 13).padding(.vertical, 8)
                            .allowsHitTesting(false).accessibilityHidden(true)
                    }
                }
                .background(rahmen(rueckmeldung(feld)))
            if let r = rueckmeldung(feld) { marke(r) }
        }
    }
}

/// Editor für SQL und Pseudocode: Festbreite, ohne Autokorrektur und ohne typografische Zeichen. TextEditor macht aus
/// ' ein ’ und aus -- einen Gedankenstrich, damit liefe keine SQL-Anweisung; abschalten lässt sich das nur an UITextView.
private struct Codefeld: UIViewRepresentable {
    @Binding var text: String
    let beschriftung: String
    let gesperrt: Bool

    func makeCoordinator() -> Koordinator { Koordinator(self) }

    func makeUIView(context: Context) -> UITextView {
        let feld = UITextView()
        feld.font = UIFontMetrics(forTextStyle: .callout).scaledFont(for: .monospacedSystemFont(ofSize: 16, weight: .regular))
        feld.adjustsFontForContentSizeCategory = true
        feld.backgroundColor = .clear
        feld.textContainerInset = UIEdgeInsets(top: 8, left: 8, bottom: 8, right: 8)
        feld.autocorrectionType = .no
        feld.autocapitalizationType = .none
        feld.spellCheckingType = .no
        feld.smartQuotesType = .no
        feld.smartDashesType = .no
        feld.smartInsertDeleteType = .no
        feld.accessibilityLabel = beschriftung
        feld.delegate = context.coordinator
        // die Tastatur hat hier kein „Fertig“: ↵ ist eine neue Zeile
        let leiste = UIToolbar(frame: CGRect(x: 0, y: 0, width: 320, height: 44))
        leiste.items = [UIBarButtonItem(systemItem: .flexibleSpace),
                        UIBarButtonItem(title: "Fertig", primaryAction: UIAction { [weak feld] _ in feld?.resignFirstResponder() })]
        feld.inputAccessoryView = leiste
        return feld
    }

    func updateUIView(_ feld: UITextView, context: Context) {
        context.coordinator.eltern = self
        if feld.text != text { feld.text = text }
        feld.isEditable = !gesperrt
    }

    final class Koordinator: NSObject, UITextViewDelegate {
        var eltern: Codefeld

        init(_ eltern: Codefeld) { self.eltern = eltern }

        func textViewDidChange(_ feld: UITextView) { eltern.text = feld.text }
    }
}

/// Tastatur schließen, auch die des Code-Editors (UITextView kennt den Fokus von SwiftUI nicht): nach dem Prüfen verdeckt
/// sie die Rückmeldung nicht.
@MainActor
func rechnenTastaturSchliessen() {
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
}
