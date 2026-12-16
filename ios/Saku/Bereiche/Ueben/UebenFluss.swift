import SwiftUI

/// Behelf für `SakuFluss`, auch in der Notiz der Themen: Beim Setzen rechnet `SakuFluss` mit seiner eigenen, auf Pixel
/// gerundeten Breite. Fehlt dabei ein Bruchteil, rutscht das letzte Kind einer vollen Zeile in die nächste und liegt über
/// dem, was darunter folgt. Dieser Fluss meldet 1 pt mehr Breite, als seine Zeilen brauchen.
/// Entfällt, sobald `SakuFluss` beim Umbrechen eine Toleranz hat.
struct UebenFluss: Layout {
    var abstand: CGFloat = 8
    var zeilenabstand: CGFloat = 8

    private var fluss: SakuFluss { SakuFluss(abstand: abstand, zeilenabstand: zeilenabstand) }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        var groesse = fluss.sizeThatFits(proposal: proposal, subviews: subviews, cache: &cache)
        groesse.width += 1
        return groesse
    }

    func placeSubviews(in rahmen: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        fluss.placeSubviews(in: rahmen, proposal: proposal, subviews: subviews, cache: &cache)
    }
}
