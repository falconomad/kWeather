import Foundation

/// Decides how many pictures a second make sense right now, and how sharp they may be. It knows nothing about drawing.
///
/// The stage behind the character: 60 while something moves, 30 at rest, and less when the phone needs to save energy or
/// nobody has touched it for a while. The character itself has a pace of its own: always 60, and 120 under a finger.
struct Pacing {
    /// How warm the phone is. The names follow those of the system.
    enum Heat: Int { case nominal, fair, serious, critical }

    var isLowPower = false
    var heat = Heat.nominal
    private(set) var rate = 60
    /// Seconds since a finger, the page, the fold or the weather last changed anything.
    private var untouched = 0.0
    /// Seconds since something last moved quickly.
    private var calmFor = 1.0
    /// For how long drops must do with every second picture, because the graphics chip needs too long for one.
    private var tooCostly = 0.0, penalty = 30.0

    /// The movement goes on for a moment after it has become slow. Otherwise the pace would jump up and down while something swings.
    static let linger = 0.3

    var saves: Bool { isLowPower || heat.rawValue >= Heat.serious.rawValue }
    /// Somebody left the phone on the table. A little slower looks the same from there, and saves a third to a half.
    var isResting: Bool { untouched > 45 }
    /// Half as many pictures are enough for everything.
    var isSlow: Bool { saves || isResting }

    mutating func wake() { untouched = 0 }

    mutating func step(_ dt: Double, isLively: Bool, isScrolling: Bool = false, isFalling: Bool = false) {
        untouched += dt
        calmFor = isLively ? 0 : calmFor + dt
        let isFast = calmFor < Self.linger || isScrolling || isFalling
        rate = isFast ? (isSlow && !isScrolling ? 30 : 60) : (isSlow ? 20 : 30)
        tooCostly = max(0, tooCostly - dt)
    }

    // MARK: The character

    /// Pictures of the character a second. Its sway is slow, but the eye follows it, so it gets 60 at rest too.
    private(set) var figureRate = 60
    /// Moved by a finger, and not yet at rest again.
    private var isExcited = false
    private var figureCalmFor = 1.0
    /// For how long a pace is out of reach because the chip was too slow for it. Twice as long after every setback.
    private struct Limit {
        var late = 0, pause = 0.0, penalty = 30.0
        mutating func took(tooLong: Bool, inARow count: Int) {
            late = tooLong ? late + 1 : 0
            guard late >= count else { return }
            late = 0
            pause = penalty
            penalty = min(600, penalty * 2)
        }
    }
    private var fast = Limit(), full = Limit()

    /// `isStill` with Reduce Motion, when nothing sways. `fastest` is what the screen can show.
    mutating func stepFigure(_ dt: Double, isTouched: Bool, isBusy: Bool, isStill: Bool = false, isScrolling: Bool = false, fastest: Int = 60) {
        fast.pause = max(0, fast.pause - dt)
        full.pause = max(0, full.pause - dt)
        figureCalmFor = isTouched || isBusy ? 0 : figureCalmFor + dt
        if isTouched { isExcited = true } else if figureCalmFor >= Self.linger { isExcited = false }
        if saves || full.pause > 0 || (isStill && figureCalmFor >= Self.linger) {
            figureRate = 30
        } else {
            figureRate = isExcited && !isScrolling && fastest >= 120 && fast.pause == 0 ? 120 : 60
        }
    }

    /// The chip needed `seconds` for a picture of the character. It may take a moment to speed up, so only many in a row count.
    /// `canBeCheaper` while the picture could still be drawn less sharply. That comes first, before the pace drops below 60.
    mutating func figureTook(_ seconds: Double, canBeCheaper: Bool) {
        if figureRate > 60 { fast.took(tooLong: seconds > 0.9 / 120, inARow: 24) }
        else if figureRate == 60 { full.took(tooLong: !canBeCheaper && seconds > 0.95 / 60, inARow: 60) }
    }

    /// Whether the drops that fall from a cloud may have every picture. Not on a phone that needs most of its time to draw one.
    mutating func affordsDrops(chip seconds: Double) -> Bool {
        if tooCostly > 0 { return false }
        guard seconds > 0.009 else { return true }
        tooCostly = penalty
        // Twice as long after every setback, so that it doesn't swing to and fro.
        penalty = min(600, penalty * 2)
        return false
    }

    /// The most pixels per point that are allowed. A slower pace alone doesn't cool a phone whose every picture stays as costly as before.
    func sharpest(native: Double) -> Double {
        switch heat {
        case .nominal, .fair: return native
        case .serious: return max(2, native - 0.5)
        case .critical: return 2
        }
    }
    /// A warm phone keeps the sharpness it has, but doesn't try more.
    var maySharpen: Bool { heat == .nominal }
}
