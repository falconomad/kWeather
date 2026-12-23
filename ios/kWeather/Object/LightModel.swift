import CoreGraphics
import Observation

/// Where the sun or the moon is on screen. The object writes it, and the whole app is lit by it.
@MainActor
@Observable
final class LightModel {
    /// In window coordinates. Nil until the object has been drawn once.
    private(set) var point: CGPoint?
    /// How far a finger has moved it from its resting place: right and up are positive.
    private(set) var offset = CGVector.zero
    /// 1 while the sun is up, 0 once it has set into the fold of an iPhone Duo.
    private(set) var presence = 1.0

    /// Tiny changes are skipped, so the screen is only redrawn while the light really moves.
    func move(to new: CGPoint, offset: CGVector, presence: Double) {
        if let point, abs(point.x - new.x) < 0.5, abs(point.y - new.y) < 0.5, abs(self.presence - min(1, max(0, presence))) < 0.003 { return }
        point = new
        // Scrolling moves the point only. Views that follow the other two must not be redrawn for that.
        let shown = min(1, max(0, presence))
        if shown != self.presence { self.presence = shown }
        if abs(offset.dx - self.offset.dx) > 0.002 || abs(offset.dy - self.offset.dy) > 0.002 { self.offset = offset }
    }
}

/// Lets the rain cloud throw drops at the glass of the phone.
final class GlassFeed {
    /// Start point in window coordinates, direction in points per second, number of drops.
    var splash: ((CGPoint, CGVector, Int) -> Void)?
    /// The phone saves energy, or nobody has touched it for a while. Then half as many pictures of the drops are enough.
    var isSlow = false
}
