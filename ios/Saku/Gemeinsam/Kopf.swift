import SwiftUI

/// Kopf eines Bereichs wie das Makro `kopf` der Web-Oberfläche: Bild, Etikett mit Kanji, Titel in Mincho und darunter
/// optional eigener Inhalt (Satz, Knöpfe, Kennzahlen). `schmal` ist der Streifen für Üben und Unterseiten, `gross` das
/// Cockpit von Heute. Bilder: heute, keiko (Üben, Rechnen), michi, shiken, niwa, sensei, willkommen, mankai.
/// Was im Kopf steht, ist immer hell auf dunklem Bild, auch im hellen Farbschema; `SakuKnopf` und Etiketten passen sich an.
struct SakuKopf<Inhalt: View>: View {
    let bild: String
    var kanji: String?
    var wort: String?
    var titel: String?
    var schmal: Bool
    var gross: Bool
    let inhalt: Inhalt

    init(bild: String, kanji: String? = nil, wort: String? = nil, titel: String? = nil, schmal: Bool = false, gross: Bool = false,
         @ViewBuilder inhalt: () -> Inhalt) {
        self.bild = bild
        self.kanji = kanji
        self.wort = wort
        self.titel = titel
        self.schmal = schmal
        self.gross = gross
        self.inhalt = inhalt()
    }

    var body: some View {
        Group {
            if schmal {
                // in einer Zeile, solange alles passt; ein langer Titel oder große Schrift bricht um statt abzuschneiden
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        etikett
                        schmalerTitel.lineLimit(1)
                        Spacer(minLength: 0)
                        inhalt
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        etikett
                        schmalerTitel
                        inhalt
                    }
                }
                .padding(.horizontal, SakuMass.rand).padding(.vertical, 12)
                .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    etikett
                    if let titel { Text(titel).font(gross ? .titel : .mincho(22, relativeTo: .title2)).accessibilityAddTraits(.isHeader) }
                    inhalt
                }
                .padding(SakuMass.rand).padding(.top, gross ? 16 : 32)
                .frame(maxWidth: .infinity, minHeight: 112, alignment: .bottomLeading)
            }
        }
        .foregroundStyle(Color.sumi)
        .background {
            Image("kopf-\(bild)").resizable().scaledToFill().overlay(schleier).accessibilityHidden(true)
        }
        .clipShape(RoundedRectangle(cornerRadius: 10))
        // das Bild ist in beiden Farbschemata dunkel: darauf gelten die dunklen Farben
        .environment(\.colorScheme, .dark)
        .environment(\.aufBild, true)
    }

    @ViewBuilder private var etikett: some View {
        if let wort { SakuEtikett(kanji: kanji, text: wort) }
    }

    @ViewBuilder private var schmalerTitel: some View {
        if let titel { Text(titel).font(.mincho(18, relativeTo: .headline)).accessibilityAddTraits(.isHeader) }
    }

    /// Dunkelt das Bild ab, links und unten stärker: dort steht die Schrift.
    private var schleier: some View {
        let tusche = Color(red: 10 / 255, green: 10 / 255, blue: 9 / 255)
        return ZStack {
            LinearGradient(stops: [.init(color: tusche.opacity(0.82), location: 0), .init(color: tusche.opacity(0.5), location: 0.55),
                                   .init(color: tusche.opacity(0.6), location: 1)], startPoint: .leading, endPoint: .trailing)
            LinearGradient(colors: [tusche.opacity(0.1), tusche.opacity(0.5)], startPoint: .top, endPoint: .bottom)
        }
    }
}

extension SakuKopf where Inhalt == EmptyView {
    init(bild: String, kanji: String? = nil, wort: String? = nil, titel: String? = nil, schmal: Bool = false) {
        self.init(bild: bild, kanji: kanji, wort: wort, titel: titel, schmal: schmal) { EmptyView() }
    }
}

/// Seite eines Bereichs: Papier, Seitenrand, höchstens `breite`, der Inhalt scrollt. Mit `titel` trägt der Kopf den Namen
/// der Seite wie ein großer Titel von iOS: In der Navigationsleiste erscheint er erst, wenn der Kopf weggescrollt ist.
struct SakuSeite<Inhalt: View>: View {
    var titel: String?
    var breite = SakuMass.lesebreite
    @ViewBuilder let inhalt: Inhalt
    @State private var gescrollt = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SakuMass.rand) { inhalt }
                .frame(maxWidth: breite, alignment: .leading)
                .padding(.horizontal, SakuMass.rand).padding(.bottom, SakuMass.abschnitt)
                .frame(maxWidth: .infinity)
        }
        .foregroundStyle(Color.sumi)
        .background(Color.washi.ignoresSafeArea())
        .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 48 } action: { _, neu in gescrollt = neu }
        .modifier(SakuSeitentitel(titel: titel, sichtbar: gescrollt))
    }
}

private struct SakuSeitentitel: ViewModifier {
    let titel: String?
    let sichtbar: Bool
    @Environment(\.horizontalSizeClass) private var breite

    func body(content: Content) -> some View {
        if let titel {
            content
                .navigationTitle(titel)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    // breit (iPad) steht der Titel neben der Leiste der Bereiche: dort bleibt er, wie iOS ihn setzt
                    if breite == .compact {
                        ToolbarItem(placement: .principal) {
                            Text(titel).font(.mincho(18, relativeTo: .headline)).foregroundStyle(Color.sumi)
                                .opacity(sichtbar ? 1 : 0)
                                .bewegung(.sakuKurz, value: sichtbar)
                                .accessibilityHidden(true)  // der Titel der Leiste wird schon vorgelesen
                        }
                    }
                }
        } else {
            content
        }
    }
}
