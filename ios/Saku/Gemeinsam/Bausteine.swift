import SwiftUI

/// Maße aus docs/DESIGN.md. Abstände nur aus der Reihe 4 · 8 · 12 · 16 · 24 · 32 · 48 · 64 · 96.
enum SakuMass {
    static let rand: CGFloat = 16          // Seitenrand, Innenrand einer Karte, Abstand zwischen Karten
    static let abschnitt: CGFloat = 32     // zwischen Abschnitten ohne eigene Fläche
    static let radius: CGFloat = 6
    static let tippflaeche: CGFloat = 44
    static let lesebreite: CGFloat = 760
    static let weit: CGFloat = 1100        // zweispaltig (Heute auf dem iPad)
}

extension EnvironmentValues {
    /// Im Bereichs-Kopf: Bausteine stehen hell auf einem dunklen Bild statt auf Papier.
    @Entry var aufBild = false
}

extension View {
    /// Etikett über Titeln: Versalien, gesperrt, gedämpft (Bereichsnamen, Abschnitte).
    func etikett() -> some View {
        modifier(SakuEtikettStil())
    }

    /// Fläche ohne Innenrand: 1 px Linie, 6 px Radius, kein Schatten.
    func flaeche() -> some View {
        background(Color.washiHell, in: RoundedRectangle(cornerRadius: SakuMass.radius))
            .overlay(RoundedRectangle(cornerRadius: SakuMass.radius).strokeBorder(Color.linie, lineWidth: 1))
    }

    /// Fläche einer Karte: wie `flaeche()`, mit Innenrand und über die ganze Breite.
    func karte() -> some View {
        padding(SakuMass.rand).frame(maxWidth: .infinity, alignment: .leading).flaeche()
    }

    /// Innenrand und Mindesthöhe einer Zeile in `SakuGruppe` oder einer Fläche; `SakuZeile` bringt ihn schon mit.
    func zeile() -> some View {
        padding(.horizontal, SakuMass.rand).padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: SakuMass.tippflaeche, alignment: .leading)
    }

    /// Papier als Grund, auch unter Listen und Formularen des Systems.
    func papier() -> some View {
        scrollContentBackground(.hidden).background(Color.washi.ignoresSafeArea())
    }

    /// Eingabefeld auf Papier: Fläche mit Linie, mindestens 44 pt hoch; im Fokus der Ring in Zinnoberrot.
    func eingabefeld(fokus: Bool = false) -> some View {
        padding(.horizontal, 12)
            .frame(minHeight: SakuMass.tippflaeche)
            .background(Color.washiHell, in: RoundedRectangle(cornerRadius: SakuMass.radius))
            .overlay(RoundedRectangle(cornerRadius: SakuMass.radius).strokeBorder(fokus ? Color.shu : Color.linie, lineWidth: fokus ? 2 : 1))
            .tint(Color.shu)  // Schreibmarke
    }
}

private struct SakuEtikettStil: ViewModifier {
    @Environment(\.aufBild) private var aufBild

    func body(content: Content) -> some View {
        content.font(.etikett).textCase(.uppercase).tracking(1.3)
            .foregroundStyle(aufBild ? Color.sumi.opacity(0.8) : Color.sumiMittel)
    }
}

/// Etikett mit Kanji davor: das Kanji schmückt nur, das deutsche Wort trägt die Bedeutung.
struct SakuEtikett: View {
    var kanji: String? = nil
    let text: String
    @Environment(\.aufBild) private var aufBild

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            if let kanji {
                Text(kanji).font(.mincho(13, relativeTo: .caption2))
                    .foregroundStyle(aufBild ? Color.sumi.opacity(0.8) : Color.shu)
                    .accessibilityHidden(true)
            }
            Text(text).etikett()
        }
    }
}

/// Abschnitt: Etikett, rechts ein kleiner Zusatz, der Inhalt und darunter optional ein erklärender Satz.
/// Mit `.karte()` wird er zur Karte; mit einer `SakuGruppe` als Inhalt zum Abschnitt einer Liste oder eines Formulars.
struct SakuAbschnitt<Inhalt: View>: View {
    let titel: String
    var kanji: String?
    var zusatz: String?
    var fuss: String?
    let inhalt: Inhalt

    init(_ titel: String, kanji: String? = nil, zusatz: String? = nil, fuss: String? = nil, @ViewBuilder inhalt: () -> Inhalt) {
        self.titel = titel
        self.kanji = kanji
        self.zusatz = zusatz
        self.fuss = fuss
        self.inhalt = inhalt()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // nebeneinander, solange beides in eine Zeile passt; sonst steht der Zusatz unter dem Etikett
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) {
                    kopf.lineLimit(1)
                    Spacer(minLength: 12)
                    zusatzText
                }
                VStack(alignment: .leading, spacing: 4) {
                    kopf
                    zusatzText
                }
            }
            inhalt
            if let fuss { Text(fuss).kleinGedaempft() }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var kopf: some View {
        SakuEtikett(kanji: kanji, text: titel).accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder private var zusatzText: some View {
        if let zusatz { Text(zusatz).kleinGedaempft() }
    }
}

/// Zeilen in einer Fläche, dazwischen feine Linien: Listen und Formulare auf Papier statt der grauen Gruppen von iOS.
/// Jede Zeile ist eine `SakuZeile` oder endet mit `.zeile()`.
struct SakuGruppe<Inhalt: View>: View {
    @ViewBuilder let inhalt: Inhalt

    var body: some View {
        VStack(spacing: 0) {
            Group(subviews: inhalt) { zeilen in
                ForEach(zeilen) { zeile in
                    if zeile.id != zeilen.first?.id { Color.linie.frame(height: 1) }
                    zeile
                }
            }
        }
        .flaeche()
    }
}

/// Zeile mit Pfeil: Titel, darunter ein Satz, davor optional ein Zeichen; mindestens 44 pt hoch. Als Inhalt eines Knopfs
/// oder Verweises: `Button { … } label: { SakuZeile("Fahrplan", text: "Prognose bis zur Prüfung") }.buttonStyle(.zeile)`
struct SakuZeile<Vorn: View>: View {
    let titel: String
    var text: String?
    var pfeil: Bool
    let vorn: Vorn

    init(_ titel: String, text: String? = nil, pfeil: Bool = true, @ViewBuilder vorn: () -> Vorn) {
        self.titel = titel
        self.text = text
        self.pfeil = pfeil
        self.vorn = vorn()
    }

    var body: some View {
        HStack(spacing: 12) {
            vorn
            VStack(alignment: .leading, spacing: 2) {
                Text(titel).foregroundStyle(Color.sumi)
                if let text { Text(text).kleinGedaempft() }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 8)
            if pfeil {
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Color.sumiMittel).accessibilityHidden(true)
            }
        }
        .zeile()
        .contentShape(Rectangle())
    }
}

extension SakuZeile where Vorn == EmptyView {
    init(_ titel: String, text: String? = nil, pfeil: Bool = true) {
        self.init(titel, text: text, pfeil: pfeil) { EmptyView() }
    }
}

/// Knopf, der wie eine Zeile aussieht: gedrückt tritt sie zurück, sonst trägt der Inhalt das Aussehen.
struct SakuZeilenStil: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.contentShape(Rectangle()).opacity(configuration.isPressed ? 0.5 : 1)
    }
}

extension ButtonStyle where Self == SakuZeilenStil {
    static var zeile: SakuZeilenStil { SakuZeilenStil() }
}

/// Verweis im Text: unterstrichen in Tusche wie Links im Fließtext der Web-Oberfläche, Tippfläche 44 pt hoch.
/// `Button("Ähnliches rechnen") { … }.buttonStyle(.verweis)`; ohne Stil sähe ein Knopf jetzt aus wie Text.
struct SakuVerweisStil: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.underline().multilineTextAlignment(.leading)
            .frame(minHeight: SakuMass.tippflaeche).contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.5 : 1)
    }
}

extension ButtonStyle where Self == SakuVerweisStil {
    static var verweis: SakuVerweisStil { SakuVerweisStil() }
}

/// Kennzahl: große, leichte Zahl mit tabellarischen Ziffern, darunter das Wort als Etikett.
struct SakuKennzahl: View {
    let zahl: String
    let wort: String

    init(_ zahl: String, _ wort: String) {
        self.zahl = zahl
        self.wort = wort
    }

    init(_ zahl: Int, _ wort: String) {
        self.init("\(zahl)", wort)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(zahl).font(.zahl)
            Text(wort).etikett()
        }
        .accessibilityElement(children: .combine)
    }
}

/// Fortschritt als feine Linie, 2 pt hoch; `anteil` von 0 bis 1. Für Vorleser mit `.accessibilityLabel` benennen
/// oder, wenn die Zahl daneben steht, mit `.accessibilityHidden(true)` ausblenden.
struct SakuFortschritt: View {
    let anteil: Double
    var farbe = Color.sumi

    private var begrenzt: Double { min(max(anteil, 0), 1) }

    var body: some View {
        Capsule().fill(Color.linie)
            .overlay(alignment: .leading) {
                GeometryReader { flaeche in
                    Capsule().fill(farbe).frame(width: flaeche.size.width * begrenzt)
                }
            }
            .frame(height: 2)
            .bewegung(.sakuMittel, value: begrenzt)
            .accessibilityElement()
            .accessibilityValue("\(Int((begrenzt * 100).rounded())) %")
    }
}

/// Gestapelter Statusbalken aus Anteilen (0 bis 1) der Breite, z. B. sicher, im Aufbau, wackelig, neu; die Zahlen dazu
/// stehen als Text daneben.
struct SakuBalken: View {
    let teile: [(anteil: Double, farbe: Color)]
    var hoehe: CGFloat = 4

    var body: some View {
        GeometryReader { flaeche in
            HStack(spacing: 0) {
                ForEach(Array(teile.enumerated()), id: \.offset) { _, teil in
                    teil.farbe.frame(width: flaeche.size.width * min(max(teil.anteil, 0), 1))
                }
            }
            .clipShape(Capsule())
        }
        .frame(height: hoehe)
        .accessibilityHidden(true)
    }
}

/// Hinweis mit feiner Linie links: Matcha für Gutes und Neutrales, Karmin für Fehler, Indigo für Sensei.
struct SakuHinweis: View {
    enum Art { case hinweis, fehler, sensei }

    let text: String
    var art: Art

    init(_ text: String, art: Art = .hinweis) {
        self.text = text
        self.art = art
    }

    private var farbe: Color {
        switch art {
        case .hinweis: .matcha
        case .fehler: .beni
        case .sensei: .ai
        }
    }

    var body: some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(Color.sumi)
            .fixedSize(horizontal: false, vertical: true)  // ein Hinweis wird nie gekürzt, auch wenn der Platz darum knapp ist
            .padding(.horizontal, SakuMass.rand).padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.washiHell)
            .overlay(alignment: .leading) { farbe.frame(width: 2) }
            .clipShape(UnevenRoundedRectangle(bottomTrailingRadius: SakuMass.radius, topTrailingRadius: SakuMass.radius))
    }
}

/// Chip: kleine Wahl in einer Reihe (Terminvorschläge, Filter); der gewählte gefüllt und mit kräftigerem Rand.
/// Die Tippfläche ist 44 pt hoch, die Form darin kleiner.
struct SakuChip: View {
    let titel: String
    var aktiv = false
    let aktion: () -> Void

    var body: some View {
        Button(action: aktion) {
            Text(titel)
                .font(.footnote).monospacedDigit()
                .foregroundStyle(aktiv ? Color.sumi : Color.sumiMittel)
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(aktiv ? Color.flaeche : Color.clear, in: Capsule())
                .overlay(Capsule().strokeBorder(aktiv ? Color.sumiMittel : Color.linie, lineWidth: 1))
                .frame(minHeight: SakuMass.tippflaeche)
        }
        .buttonStyle(.zeile)
        .accessibilityAddTraits(aktiv ? .isSelected : [])
    }
}

/// Leerer Zustand oder Fehler: ruhig in der Mitte, Titel in Mincho, darunter ein Satz und optional ein Knopf.
struct SakuLeer<Knopf: View>: View {
    let titel: String
    var text: String?
    var kanji: String?
    let knopf: Knopf

    init(_ titel: String, text: String? = nil, kanji: String? = nil, @ViewBuilder knopf: () -> Knopf) {
        self.titel = titel
        self.text = text
        self.kanji = kanji
        self.knopf = knopf()
    }

    var body: some View {
        VStack(spacing: 12) {
            if let kanji {
                Text(kanji).font(.mincho(48, relativeTo: .largeTitle)).foregroundStyle(Color.sumiMittel.opacity(0.5)).accessibilityHidden(true)
            }
            Text(titel).font(.ueberschrift).foregroundStyle(Color.sumi)
            if let text { Text(text).font(.subheadline).foregroundStyle(Color.sumiMittel) }
            knopf.padding(.top, 4)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: 420)
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.washi)
    }
}

extension SakuLeer where Knopf == EmptyView {
    init(_ titel: String, text: String? = nil, kanji: String? = nil) {
        self.init(titel, text: text, kanji: kanji) { EmptyView() }
    }
}

/// Reiht seine Kinder wie Wörter: nebeneinander, und was nicht mehr passt, in die nächste Zeile (Chips, Trittsteine).
struct SakuFluss: Layout {
    var abstand: CGFloat = 8
    var zeilenabstand: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        legen(breite: proposal.width ?? .infinity, subviews).groesse
    }

    func placeSubviews(in rahmen: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (kind, punkt) in zip(subviews, legen(breite: rahmen.width, subviews).punkte) {
            kind.place(at: CGPoint(x: rahmen.minX + punkt.x, y: rahmen.minY + punkt.y), proposal: ProposedViewSize(width: rahmen.width, height: nil))
        }
    }

    private func legen(breite: CGFloat, _ subviews: Subviews) -> (groesse: CGSize, punkte: [CGPoint]) {
        var punkte: [CGPoint] = [], x: CGFloat = 0, y: CGFloat = 0, hoehe: CGFloat = 0, weite: CGFloat = 0
        for kind in subviews {
            let groesse = kind.sizeThatFits(ProposedViewSize(width: breite, height: nil))
            // halber Punkt Spiel: die eigene Breite kommt auf Pixel gerundet zurück, sonst rutschte das letzte Kind einer vollen Zeile
            if x > 0, x + groesse.width > breite + 0.5 {
                x = 0
                y += hoehe + zeilenabstand
                hoehe = 0
            }
            punkte.append(CGPoint(x: x, y: y))
            x += groesse.width + abstand
            hoehe = max(hoehe, groesse.height)
            weite = max(weite, x - abstand)
        }
        return (CGSize(width: weite, height: y + hoehe), punkte)
    }
}

// FahrplanAnsicht nutzt noch die Namen aus Heute; entfallen, sobald sie umgestellt ist (Prüfliste in docs/DESIGN.md).
typealias HeuteEtikett = SakuEtikett
typealias HeuteBalken = SakuBalken
