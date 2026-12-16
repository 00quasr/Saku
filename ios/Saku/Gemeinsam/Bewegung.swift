import SwiftUI

/// Zeiten und Kurven aus docs/DESIGN.md. Bewegung nur mit Bedeutung: etwas erscheint, ändert sich oder ist geschafft.
extension Animation {
    static let sakuKurz = Animation.easeOut(duration: 0.15)                       // Druck, Fokus, Bereichswechsel
    static let sakuMittel = Animation.easeOut(duration: 0.25)                     // Ein- und Ausblenden, Aufklappen
    static let sakuTusche = Animation.easeOut(duration: 0.45)                     // Tusche-Einblendung
    static let sakuStempel = Animation.spring(response: 0.35, dampingFraction: 0.6)  // Stempel, leicht federnd
    static let sakuEnso = Animation.timingCurve(0.65, 0, 0.35, 1, duration: 1.4)  // Ensō
}

/// `withAnimation`, das „Bewegung reduzieren“ achtet: dann ändert sich der Zustand ohne Bewegung.
@MainActor func bewegt(_ animation: Animation = .sakuMittel, _ aenderung: () -> Void) {
    if UIAccessibility.isReduceMotionEnabled { aenderung() } else { withAnimation(animation, aenderung) }
}

extension View {
    /// Wie `.animation(_:value:)`, aber aus bei „Bewegung reduzieren“.
    func bewegung<Wert: Equatable>(_ animation: Animation, value: Wert) -> some View {
        modifier(SakuBewegung(animation: animation, wert: value))
    }
}

private struct SakuBewegung<Wert: Equatable>: ViewModifier {
    let animation: Animation
    let wert: Wert
    @Environment(\.accessibilityReduceMotion) private var ruhig

    func body(content: Content) -> some View {
        content.animation(ruhig ? nil : animation, value: wert)
    }
}

extension AnyTransition {
    /// Tusche-Einblendung: erscheint wie Tusche, die ins Papier zieht (Deckkraft und Unschärfe, 450 ms), z. B. der
    /// Lösungshinweis. `.transition(.tusche)` genügt, die Dauer bringt der Übergang mit; aus bei „Bewegung reduzieren“.
    static var tusche: AnyTransition {
        .modifier(active: SakuTusche(da: false), identity: SakuTusche(da: true)).animation(.sakuTusche)
    }
}

private struct SakuTusche: ViewModifier {
    let da: Bool
    @Environment(\.accessibilityReduceMotion) private var ruhig

    func body(content: Content) -> some View {
        content.opacity(da || ruhig ? 1 : 0).blur(radius: da || ruhig ? 0 : 6)
    }
}
