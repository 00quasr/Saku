import SwiftUI
import UIKit

/// Die Eingabefelder einer Rechenaufgabe, nativ: Eingabetabelle (Wertetabelle, Array), Editor für SQL und Pseudocode,
/// sonst je Feld Beschriftung, Eingabe mit passender Tastatur und Einheit. Nach dem Prüfen (`ergebnis`) stehen sie fest
/// und zeigen Zeichen und Farbe, bei falschen die Lösung und den Denkfehler. Geprüft wird auf dem Server.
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
    /// Der Editor, in dem gerade getippt wird: UITextView kennt den Fokus von SwiftUI nicht.
    @State private var editorFokus: String?
    /// Rechts von der Eingabetabelle liegen noch Spalten außerhalb des Bildschirms.
    @State private var mehrSpalten = false
    /// Wie weit die Eingabetabelle seitlich geschoben ist.
    @State private var versatz: CGFloat = 0

    private typealias Feld = Rechnen.Aufgabe.Feld

    private var gesperrt: Bool { ergebnis != nil }
    private var inTabelle: Set<String> { Set(aufgabe.tabelle?.zeilen.joined().compactMap(\.feld) ?? []) }
    /// Felder mit Tastatur, in der Reihenfolge für ↵.
    private var tippfelder: [Feld] { aufgabe.felder.filter { $0.optionen.isEmpty && !istEditor($0) } }

    var body: some View {
        ScrollViewReader { leser in
            VStack(alignment: .leading, spacing: SakuMass.rand) {
                if let tabelle = aufgabe.tabelle { self.tabelle(tabelle) }
                ForEach(aufgabe.felder.filter { !inTabelle.contains($0.name) }) { feld in
                    if istEditor(feld) { editor(feld) } else { zeile(feld).id(praefix + feld.name) }
                }
            }
            // iOS rückt nur die Schreibmarke über die Tastatur: das Feld soll mit Beschriftung und Rand frei stehen
            .onChange(of: fokus.wrappedValue) { _, neu in
                if let neu, !inTabelle.contains(String(neu.dropFirst(praefix.count))) { bewegt { leser.scrollTo(neu, anchor: .center) } }
            }
        }
    }

    private func istEditor(_ feld: Feld) -> Bool { feld.typ == "sql" || feld.typ == "code" }
    private func rueckmeldung(_ feld: Feld) -> Rechnen.Feldergebnis? { ergebnis?.first { $0.name == feld.name } }
    private func bindung(_ feld: Feld) -> Binding<String> {
        Binding(get: { eingaben[feld.name] ?? "" }, set: { eingaben[feld.name] = $0 })
    }

    /// Fläche eines Felds nach dem Prüfen: Matcha oder Karmin, dazu immer das Zeichen im Feld.
    private func rahmen(_ r: Rechnen.Feldergebnis?) -> some View {
        let farbe = r.map { $0.richtig ? Color.matcha : Color.beni } ?? Color.linie
        return RoundedRectangle(cornerRadius: SakuMass.radius)
            .fill(r == nil ? Color.washiHell : farbe.opacity(0.1))
            .overlay(RoundedRectangle(cornerRadius: SakuMass.radius).strokeBorder(farbe, lineWidth: r == nil ? 1 : 1.5))
    }

    @ViewBuilder private func zeichen(_ r: Rechnen.Feldergebnis?) -> some View {
        if let r {
            Image(systemName: r.richtig ? "checkmark" : "xmark")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(r.richtig ? Color.matcha : Color.beni)
                .accessibilityHidden(true)
        }
    }

    // MARK: Feld mit Beschriftung

    private func zeile(_ feld: Feld) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(feld.label).font(.subheadline).foregroundStyle(Color.sumiMittel).accessibilityHidden(true)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if feld.optionen.isEmpty { eingabe(feld) } else { auswahl(feld) }
                if !feld.einheit.isEmpty { Text(feld.einheit).foregroundStyle(Color.sumiMittel).accessibilityHidden(true) }
            }
            if let r = rueckmeldung(feld), !r.richtig { loesung(r, einheit: feld.einheit) }
        }
    }

    private func eingabe(_ feld: Feld, eng: Bool = false) -> some View {
        let r = rueckmeldung(feld)
        let wert = eingaben[feld.name] ?? ""
        let letztes = tippfelder.last?.name == feld.name
        let schrift: Font = ["ip", "ipv6", "binaer", "hex", "liste", "pfad"].contains(feld.typ) ? .code : .body.monospacedDigit()
        // gleiche Beschriftung, andere Einheit (Dauer in s und in min): vorgelesen wird beides
        let name = feld.einheit.isEmpty ? feld.label : "\(feld.label) in \(feld.einheit)"
        return Group {
            if gesperrt {
                // Text statt eines gesperrten Felds: das dämpft iOS, und die eigene Eingabe soll neben der Lösung lesbar bleiben
                HStack(spacing: 8) {
                    Text(wert.isEmpty ? "–" : wert).font(schrift).foregroundStyle(wert.isEmpty ? Color.sumiMittel : Color.sumi)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    zeichen(r)
                }
                .padding(.horizontal, eng ? 8 : 12).padding(.vertical, 8)
                .frame(minHeight: SakuMass.tippflaeche)
                .background(rahmen(r))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(name)
                .accessibilityValue("\(wert.isEmpty ? "leer" : wert), \(r?.richtig == true ? "richtig" : "falsch")")
            } else {
                TextField(feld.platzhalter ?? "", text: bindung(feld))
                    .font(schrift)
                    .keyboardType(tastatur(feld.typ))
                    .textInputAutocapitalization(feld.typ == "hex" || feld.typ == "pfad" ? .characters : .never)
                    .autocorrectionDisabled()
                    .focused(fokus, equals: praefix + feld.name)
                    .submitLabel(letztes ? .done : .next)
                    .onSubmit { weiter(nach: feld) }
                    .padding(.horizontal, eng ? -4 : 0)  // `eingabefeld` bringt 12 mit, in schmalen Zellen bleiben 8
                    .eingabefeld(fokus: fokus.wrappedValue == praefix + feld.name)
                    .accessibilityLabel(name)
            }
        }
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
        let r = rueckmeldung(feld)
        return Menu {
            Picker(feld.label, selection: bindung(feld)) {
                Text("Keine Auswahl").tag("")
                ForEach(feld.optionen, id: \.self) { Text($0).tag($0) }
            }
        } label: {
            HStack(spacing: 8) {
                Text(wert.isEmpty ? (gesperrt ? "–" : "Bitte wählen") : wert)
                    .foregroundStyle(wert.isEmpty ? Color.sumiMittel : Color.sumi)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                if gesperrt {
                    zeichen(r)
                } else {
                    Image(systemName: "chevron.up.chevron.down").font(.footnote).foregroundStyle(Color.sumiMittel)
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
            .frame(minHeight: SakuMass.tippflaeche)
            .background(rahmen(r))
            .contentShape(Rectangle())
        }
        .buttonStyle(.zeile)
        .allowsHitTesting(!gesperrt)  // nicht `disabled`: das dämpfte die eigene Antwort
        .accessibilityLabel(feld.label)
        .accessibilityValue(wert.isEmpty ? "Keine Auswahl" : r.map { "\(wert), \($0.richtig ? "richtig" : "falsch")" } ?? wert)
    }

    /// Unter einem falschen Feld: die Lösung und der typische Denkfehler dazu.
    private func loesung(_ r: Rechnen.Feldergebnis, einheit: String = "") -> some View {
        VStack(alignment: .leading, spacing: 2) {
            if let loesung = r.loesung {
                Text("richtig: \(Text(loesung).font(.code).fontWeight(.semibold)) \(einheit)").font(.subheadline)
            }
            if let hinweis = r.denkfehler { Text(hinweis).kleinGedaempft() }
        }
    }

    // MARK: Eingabetabelle

    private func tabelle(_ tabelle: Rechnen.Aufgabe.Tabelle) -> some View {
        let felder = Dictionary(aufgabe.felder.map { ($0.name, $0) }, uniquingKeysWith: { erstes, _ in erstes })
        // die erste Spalte benennt die Zeilen (Abteilung, Durchlauf): sie bleibt beim seitlichen Schieben stehen
        let benannt = tabelle.zeilen.allSatisfy { $0.first?.feld == nil }
        return ScrollView(.horizontal) {
            Grid(alignment: .topLeading, horizontalSpacing: 8, verticalSpacing: 8) {
                GridRow {
                    ForEach(Array(tabelle.kopf.enumerated()), id: \.offset) { spalte, titel in
                        Text(titel).etikett().modifier(RechenSpalte(steht: benannt && spalte == 0, versatz: versatz))
                    }
                }
                ForEach(Array(tabelle.zeilen.enumerated()), id: \.offset) { _, zeile in
                    GridRow {
                        ForEach(Array(zeile.enumerated()), id: \.offset) { spalte, zelle in
                            if let feld = zelle.feld.flatMap({ felder[$0] }) {
                                self.zelle(feld, eng: tabelle.kopf.count > 5)
                            } else {
                                Text(zelle.text ?? "").font(.subheadline).frame(minHeight: SakuMass.tippflaeche)
                                    .modifier(RechenSpalte(steht: benannt && spalte == 0, versatz: versatz))
                            }
                        }
                    }
                }
            }
            .padding(2)  // der Fokusring liegt auf dem Rand der Zelle
            .padding(.bottom, 8)  // Platz für den Rollbalken
        }
        // wie im Web: der Rand blendet aus, hinter dem noch Spalten kommen (VLSM, Sortieren)
        .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.x + $0.containerSize.width < $0.contentSize.width - 1 } action: { _, neu in
            mehrSpalten = neu
        }
        .onScrollGeometryChange(for: CGFloat.self) { max(0, $0.contentOffset.x) } action: { _, neu in versatz = neu }
        .mask {
            HStack(spacing: 0) {
                Color.black
                LinearGradient(colors: [.black, .black.opacity(mehrSpalten ? 0 : 1)], startPoint: .leading, endPoint: .trailing).frame(width: 32)
            }
        }
        .bewegung(.sakuKurz, value: mehrSpalten)
    }

    /// Zelle mit Eingabe; unter einer falschen steht der richtige Wert. Viele Spalten (Array beim Sortieren, Hashtabelle)
    /// sind schmal, damit mehr als drei auf den Bildschirm passen.
    private func zelle(_ feld: Feld, eng: Bool) -> some View {
        let breite: CGFloat = feld.typ == "ip" ? 176 : eng ? 64 : feld.typ == "zahl" ? 88 : 136
        return VStack(alignment: .leading, spacing: 2) {
            eingabe(feld, eng: eng)
            if let r = rueckmeldung(feld), !r.richtig, let loesung = r.loesung {
                Text(loesung).font(.caption.monospaced()).foregroundStyle(Color.sumiMittel).accessibilityLabel("richtig: \(loesung)")
            }
        }
        .frame(width: breite * mass, alignment: .leading)
    }

    // MARK: SQL und Pseudocode

    private func editor(_ feld: Feld) -> some View {
        let leer = (eingaben[feld.name] ?? "").isEmpty
        let r = rueckmeldung(feld)
        let tippt = editorFokus == feld.name && !gesperrt
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(feld.label).etikett()
                Spacer(minLength: 8)
                if let r {
                    Label(r.richtig ? "Richtig" : "Falsch", systemImage: r.richtig ? "checkmark" : "xmark")
                        .font(.footnote.weight(.semibold)).foregroundStyle(r.richtig ? Color.matcha : Color.beni)
                }
            }
            Codefeld(text: bindung(feld), beschriftung: feld.label, gesperrt: gesperrt) { editorFokus = $0 ? feld.name : nil }
                .frame(height: (feld.typ == "code" ? 280 : 180) * mass)
                .overlay(alignment: .topLeading) {
                    if leer, let platzhalter = feld.platzhalter {
                        Text(platzhalter).font(.code).foregroundStyle(Color.sumiMittel)
                            .padding(.horizontal, 13).padding(.vertical, 8)
                            .allowsHitTesting(false).accessibilityHidden(true)
                    }
                }
                .background(rahmen(r))
                .overlay { if tippt { RoundedRectangle(cornerRadius: SakuMass.radius).strokeBorder(Color.shu, lineWidth: 2) } }
            if let r, !r.richtig { loesung(r) }
        }
    }
}

/// Zelle der ersten Spalte einer Eingabetabelle: wandert mit dem seitlichen Schieben mit und deckt, was unter ihr durchläuft.
private struct RechenSpalte: ViewModifier {
    let steht: Bool
    let versatz: CGFloat

    func body(content: Content) -> some View {
        if steht {
            // so breit und hoch wie Spalte und Zeile, dazu der Abstand zur nächsten Spalte und der Rand für den Fokusring
            content.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .padding(.trailing, 8).padding(.leading, 2).background(Color.washi).padding(.trailing, -8).padding(.leading, -2)
                .gridCellUnsizedAxes([.horizontal, .vertical])
                .offset(x: versatz).zIndex(1)
        } else {
            content
        }
    }
}

/// Editor für SQL und Pseudocode: Festbreite, ohne Autokorrektur und ohne typografische Zeichen. TextEditor macht aus
/// ' ein ’ und aus -- einen Gedankenstrich, damit liefe keine SQL-Anweisung; abschalten lässt sich das nur an UITextView.
private struct Codefeld: UIViewRepresentable {
    @Binding var text: String
    let beschriftung: String
    let gesperrt: Bool
    /// Der Editor hat den Fokus bekommen oder verloren.
    let tippt: (Bool) -> Void

    func makeCoordinator() -> Koordinator { Koordinator(self) }

    func makeUIView(context: Context) -> UITextView {
        let feld = UITextView()
        feld.font = UIFontMetrics(forTextStyle: .callout).scaledFont(for: .monospacedSystemFont(ofSize: 16, weight: .regular))
        feld.adjustsFontForContentSizeCategory = true
        feld.backgroundColor = .clear
        feld.textColor = UIColor(Color.sumi)
        feld.tintColor = UIColor(Color.shu)  // Schreibmarke wie in `eingabefeld`
        feld.textContainerInset = UIEdgeInsets(top: 8, left: 8, bottom: 8, right: 8)
        feld.autocorrectionType = .no
        feld.autocapitalizationType = .none
        feld.spellCheckingType = .no
        feld.smartQuotesType = .no
        feld.smartDashesType = .no
        feld.smartInsertDeleteType = .no
        feld.accessibilityLabel = beschriftung
        feld.delegate = context.coordinator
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
        func textViewDidEndEditing(_ feld: UITextView) { eltern.tippt(false) }
        func textViewDidChangeSelection(_ feld: UITextView) { zeigeMarke(feld) }

        func textViewDidBeginEditing(_ feld: UITextView) {
            eltern.tippt(true)
            // erst wenn die Tastatur steht, kennt die Seite ihren freien Platz
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self, weak feld] in feld.map { self?.zeigeMarke($0) } }
        }

        /// Das Feld scrollt nur in sich; hinter Leiste und Tastatur sieht es nicht. Die Seite rückt deshalb nach, bis die
        /// Schreibmarke frei steht.
        private func zeigeMarke(_ feld: UITextView) {
            guard feld.isFirstResponder, let stelle = feld.selectedTextRange?.end else { return }
            var aussen = feld.superview
            while let ansicht = aussen, !(ansicht is UIScrollView) { aussen = ansicht.superview }
            guard let seite = aussen as? UIScrollView else { return }
            seite.scrollRectToVisible(feld.convert(feld.caretRect(for: stelle).insetBy(dx: 0, dy: -24), to: seite), animated: true)
        }
    }
}
