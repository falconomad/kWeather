import SwiftUI

// iPhone Duo. Apple's rule: the hinge angle is for effects, and the reserved region is for layout.
// These calls need Xcode 27.1 or later. With an older Xcode, delete IPHONE_DUO from
// Build Settings > Active Compilation Conditions, and the rest of the app still builds.

/// Where the fold runs through a view, and whether the phone is bent right now.
struct Fold: Equatable {
    var frame: CGRect
    var isBent: Bool
    /// The fold runs from side to side: the phone stands or lies like a laptop.
    var isHorizontal: Bool { frame.width >= frame.height }
}

extension GeometryProxy {
    /// Also reported while the phone is flat, so that the layout is ready before it bends.
    /// Nil on the outer screen and on every other iPhone.
    var fold: Fold? {
        #if IPHONE_DUO
        if #available(iOS 27.1, *) {
            return reservedRegions(kind: .division, options: [.includeInactive]).first
                .map { Fold(frame: $0.frame, isBent: $0.isActive) }
        }
        #endif
        return nil
    }
}

/// Moves the numbers with the page they are printed on, like a pop-up book.
struct PageTurn: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var calm
    var hinge: HingeFeed
    var isHorizontal: Bool

    func body(content: Content) -> some View {
        let shut = calm ? 0 : 1 - hinge.openness
        content
            .rotation3DEffect(.degrees(shut * (isHorizontal ? 38 : -38)), axis: isHorizontal ? (x: 1, y: 0, z: 0) : (x: 0, y: 1, z: 0),
                              anchor: isHorizontal ? .top : .leading, perspective: 0.5)
            .offset(x: isHorizontal ? 0 : -shut * 46, y: isHorizontal ? -shut * 40 : 0)
            .opacity(1 - shut * 0.9)
    }
}

extension View {
    @ViewBuilder
    func feedsHinge(_ feed: HingeFeed) -> some View {
        #if IPHONE_DUO
        if #available(iOS 27.1, *) {
            onHingeChange { _, context in feed.angle = context.hinge.map { $0.angle.degrees } }
        } else {
            self
        }
        #else
        self
        #endif
    }
}
