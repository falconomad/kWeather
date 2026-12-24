import Foundation
import Observation

/// What the weather asks of the object.
struct ObjectInput: Equatable {
    var form = Form.sun
    var sky = Sky(top: .init(0.45, 0.74, 0.97), bottom: .init(0.9, 0.96, 1), daylight: 1)
    var windSpeed = 10.0        // km/h
    var cloudCover = 0.5
    var wetness = 0.5
    var humidity = 0.6
    var pressure = 1013.0
    var moonPhase = 0.5
    var icy = false            // turns the lake on iPhone Duo to ice
    var isHot = false           // makes the sun angry
    var calm = false            // Reduce Motion
}

/// Same memory layout as Uniforms in Object.metal.
struct ObjectUniforms {
    var frame = SIMD4<Float>(), state = SIMD4<Float>(), air = SIMD4<Float>(), pose = SIMD4<Float>()
    var top = SIMD4<Float>(), bottom = SIMD4<Float>(), moon = SIMD4<Float>(), poke = SIMD4<Float>()
    var stage = SIMD4<Float>(), fold = SIMD4<Float>(), light = SIMD4<Float>()
    var screen = SIMD4<Float>(), slot = SIMD4<Float>(), mood = SIMD4<Float>()
}

/// Where the object sits in its view, in pixels from the top left.
struct ObjectStage: Equatable {
    var centre: SIMD2<Double>
    var halfSize: Double
    /// Set when the screen folds across: everything below this line is water.
    var waterline: Double?
    /// The fold runs top to bottom, so closing presses from the sides.
    var pressesSideways = false
    /// Size of the drawing in pixels, and pixels per point.
    var screen = SIMD2<Double>(1, 1)
    var scale = 1.0
    /// The object is cut off to the right of this line while it slips in or out of the spine.
    var cutoff: Double?
    /// False for small previews, which don't light a whole screen.
    var lightsScreen = true
}

/// The live hinge angle of an iPhone Duo in degrees: 180 is flat. Nil on every other iPhone.
/// The angle feeds drawing and effects, never the layout.
@Observable
final class HingeFeed {
    /// Read by the drawing code on every frame, so it doesn't refresh any views.
    @ObservationIgnored var angle: Double? {
        didSet {
            let new = angle.map(Self.openness) ?? 1
            if abs(new - openness) > 0.004 || (new != openness && (new == 0 || new == 1)) { openness = new }
        }
    }
    /// 0 when the phone is nearly shut, 1 when it is open enough to read. Views may follow this one.
    private(set) var openness = 1.0

    static func openness(_ angle: Double) -> Double { Sky.smooth(22, 96, angle) }
}

/// How the object comes and goes when an iPhone Duo folds.
enum FoldRole {
    /// Inner screen: the hinge pulls the object into the fold and out again.
    case followsHinge
    /// Outer screen: the object slips out of the spine, and back into it when the phone opens.
    case leavesSpine
}

/// Springs, spin and melting. It knows nothing about drawing.
struct ObjectMotion {
    private(set) var from = Form.sun, to = Form.sun
    private(set) var morph = 1.0
    private var started = false
    private var time = 0.0, spin = 0.0, spinSpeed = 0.0
    private var kick = 0.0, kickSpeed = 0.0
    private var yaw = 0.0, yawSpeed = 0.0, pitch = 0.0, pitchSpeed = 0.0
    private var bolt = 0.0, nextBolt = 2.0, boltShape = 0.7
    /// Rises while the storm cloud holds its breath before a strike.
    private var charge = 0.0
    /// How loud the last strike should be: 1 after a touch, less when it came by itself. 0 once it has been heard.
    private var thunder = 0.0
    private var heat = 0.0
    /// Pouring rain: now and then the cloud shakes itself like a wet dog.
    private var shake = 0.0, nextShake = 3.0, hasShaken = false
    private var wet = 0.5, wind = 0.0, cover = 0.5, level = 0.6, dial = 0.0
    private(set) var light = SIMD2<Double>()       // where the finger holds the sun or the moon
    private var lightSpeed = SIMD2<Double>(), pull: SIMD2<Double>?
    /// Follows the hinge: 0 while the object is hidden in the fold, 1 in its place. Always 1 on phones that don't fold.
    private(set) var presence = 1.0
    private var presenceSpeed = 0.0, metHinge = false
    private var entrance = 0.0, entranceSpeed = 0.0, patience = 0.0
    private var angle: Double?, foldSpeed = 0.0, squeeze = 0.0, loaded = false, ice = 0.0
    private var snapped = false
    private var sky = Sky(top: .zero, bottom: .one, daylight: 1)
    private var finger = SIMD2<Float>(), press = 0.0, pressTarget = 0.0

    mutating func touch(at p: SIMD2<Float>) { finger = p; pressTarget = 1 }
    /// `delta` in points, `unit` is one unit of the scene in points.
    mutating func drag(to p: SIMD2<Float>, by delta: SIMD2<Double>, unit: Double) {
        finger = p
        if isLight { pull = (pull ?? light) + SIMD2(delta.x, -delta.y) / max(unit, 1) }
        pressTarget = 0.35
        yawSpeed += delta.x * 0.055
        pitchSpeed -= delta.y * 0.03
        if to == .pinwheel { spinSpeed += delta.x * 0.05 }
    }
    mutating func release() { pressTarget = 0; pull = nil }

    private var isLight: Bool { [.sun, .sunCloud, .moon, .moonCloud].contains(to) }

    /// True while something moves quickly. Otherwise a lower frame rate looks the same and saves battery.
    var isBusy: Bool {
        if entrance != 0 || abs(presenceSpeed) > 0.02 || (presence > 0.003 && presence < 0.997) { return true }
        if morph < 1 || pull != nil || pressTarget > 0 || bolt > 0.05 || charge > 0.01 || shake > 0.03 { return true }
        // Whatever swings stands still for a moment at each end. So its place counts as well as its speed.
        let bouncing = abs(kickSpeed) + abs(kick) * 12
        let turning = abs(yawSpeed) + abs(pitchSpeed) + (abs(yaw) + abs(pitch)) * 4.7
        let swinging = abs(light.x) + abs(light.y) + (abs(lightSpeed.x) + abs(lightSpeed.y)) / 6.8
        return bouncing > 0.25 || turning > 0.05 || swinging > 0.01 || abs(foldSpeed) > 4
    }
    /// The eyes are about to close or to open. That takes an eighth of a second, too fast for 30 pictures a second.
    /// The beats are those of `mood` in Object.metal. The moon sleeps.
    var isBlinking: Bool {
        guard to != .moon, to != .moonCloud else { return false }
        let beat = time.truncatingRemainder(dividingBy: 4.7), again = (time + 2.1).truncatingRemainder(dividingBy: 11.3)
        return abs(beat - 4.3) < 0.2 || abs(again - 3.0) < 0.2
    }
    /// Drops fall from the cloud.
    var isPouring: Bool { [from, to].contains(.storm) || ([from, to].contains(.rain) && wet > 0.02) }

    /// While nobody can see it: starts the clock again, because after hours the graphics chip can't count its small steps any more.
    mutating func rest() { if time > 1800 { time = 0 } }
    /// Lightning is in the air.
    var isFlashing: Bool { bolt > 0.01 }

    mutating func tap() {
        kickSpeed += 7
        spinSpeed += to == .pinwheel ? 14 : 5
        if to == .storm { strike(1) }
    }

    /// The loudness of a new strike, once.
    mutating func takeThunder() -> Double? {
        defer { thunder = 0 }
        return thunder > 0 ? thunder : nil
    }

    private mutating func strike(_ loudness: Double) {
        thunder = loudness
        bolt = 1
        charge = 0
        kickSpeed += 3
        // The next one lands somewhere else.
        boltShape = (boltShape + Double.random(in: 0.3...0.7)).truncatingRemainder(dividingBy: 1)
    }

    /// True once after the cloud has shaken itself, for the drops on the glass.
    mutating func takeShake() -> Bool {
        defer { hasShaken = false }
        return hasShaken
    }

    /// True once after the phone was snapped open, for the vibration.
    mutating func takeSnap() -> Bool {
        defer { snapped = false }
        return snapped
    }

    /// The hinge as a pair of hands: closing squeezes the object, snapping open lets it burst.
    private mutating func follow(hinge: Double?, _ dt: Double) {
        guard let hinge else { angle = nil; foldSpeed = 0; loaded = false; squeeze *= exp(-dt * 12); return }
        let before = angle ?? hinge, now = before + (hinge - before) * min(1, dt * 18)
        angle = now
        guard dt > 0 else { return }
        foldSpeed += ((now - before) / dt - foldSpeed) * min(1, dt * 20)

        let closing = min(0.35, max(0, -foldSpeed / 900))
        let target = min(1, 1 - Sky.smooth(56, 116, now) + closing) * (isLight ? 0.3 : 1) // light and rock hardly give
        squeeze += (target - squeeze) * min(1, dt * 22)

        if now < 115 { loaded = true }
        if loaded, now > 140, foldSpeed > 170 {
            loaded = false
            snapped = true
            kickSpeed += 11
            if to == .storm { strike(1) }
            if to == .sun { spinSpeed += 7 }
        }
        if to == .pinwheel { spinSpeed += min(1500, abs(foldSpeed)) * dt * 0.16 } // flap to make wind
        if to == .fog, foldSpeed > 40 { kickSpeed += min(1500, foldSpeed) * dt * 0.05 } // opening parts the fog
    }

    private mutating func comeAndGo(_ role: FoldRole, hinge: Double?, calm: Bool, _ dt: Double) {
        guard let hinge, !calm else { presence = 1; presenceSpeed = 0; return }
        switch role {
        case .followsHinge:
            let target = HingeFeed.openness(hinge)
            if !metHinge { presence = target }
            presence += (target - presence) * min(1, dt * 9)
        case .leavesSpine:
            // Past 60 degrees this must be a narrow window on the inner screen, where nothing should hide.
            let target = hinge < 60 ? 1 - Sky.smooth(8, 45, hinge) : 1
            presenceSpeed += ((target - presence) * 95 - presenceSpeed * 14) * dt
            presence += presenceSpeed * dt
        }
        metHinge = true
    }

    /// How far the object is hidden in the fold: 0 in its place, 1 gone. It dips below 0 when it swings past its place.
    var gone: Double {
        let away = 1 - presence
        return entrance > 0 ? max(away, entrance) : away + entrance
    }

    /// The object has just changed screens. It starts out of sight in the fold and rolls into its new place.
    mutating func enter() {
        entrance = 1
        entranceSpeed = 0
        patience = 0.22            // the system is still blending the two screens
        presence = 1
        presenceSpeed = 0
    }

    private mutating func rollIn(_ dt: Double, calm: Bool) {
        guard !calm else { entrance = 0; return }
        if patience > 0 { patience -= dt; return }
        guard entrance != 0 else { return }
        entranceSpeed += (-entrance * 34 - entranceSpeed * 7.6) * dt
        entrance += entranceSpeed * dt
        if abs(entrance) < 0.002, abs(entranceSpeed) < 0.02 { entrance = 0; entranceSpeed = 0 }
    }

    /// Goes on by `dt` seconds, in steps of a sixtieth. So everything moves in exactly the same way at every pace, also when the pace changes on the way.
    /// `lean` is how far the phone is tilted sideways, -1...1. It slants the rain.
    mutating func step(_ dt: Double, _ input: ObjectInput, hinge: Double? = nil, role: FoldRole = .leavesSpine, lean: Double = 0) {
        let count = max(1, Int((dt * 60).rounded()))
        for _ in 0..<count { advance(dt / Double(count), input, hinge: hinge, role: role, lean: lean) }
    }

    private mutating func advance(_ dt: Double, _ input: ObjectInput, hinge: Double?, role: FoldRole, lean: Double) {
        time += dt
        rollIn(dt, calm: input.calm)
        follow(hinge: hinge, dt)
        comeAndGo(role, hinge: hinge, calm: input.calm, dt)
        func near(_ rate: Double) -> Double { min(1, dt * rate) }
        func clamp(_ x: Double) -> Double { min(1, max(0, x)) }

        if !started {
            started = true
            from = input.form; to = input.form; sky = input.sky
            wet = input.wetness; level = input.humidity; cover = clamp(input.cloudCover * 1.25)
        }
        if morph < 1 {
            // Changed its mind: it melts back from where it is, instead of finishing first. Both ways look alike.
            if input.form == from, from != to { (from, to, morph) = (to, from, 1 - morph) }
            // Somebody else is already waiting.
            let hurry = input.form == to ? 1.0 : 2.0
            morph = input.calm ? 1 : min(1, morph + dt / 0.85 * hurry)
            // The old form is gone. Otherwise the light of a sun that left long ago would still be drawn.
            if morph == 1 { from = to }
        } else if input.form != to {
            from = to; to = input.form; morph = 0
            kickSpeed += 1.2
        }

        kickSpeed += (-kick * 150 - kickSpeed * 9) * dt
        kick = min(1, max(-0.5, kick + kickSpeed * dt))
        yawSpeed += (-yaw * 22 - yawSpeed * 5) * dt
        pitchSpeed += (-pitch * 26 - pitchSpeed * 6) * dt
        yaw += yawSpeed * dt
        pitch += pitchSpeed * dt

        // The sun follows the finger, ever more slowly the further it goes, and swings back when let go.
        var target = SIMD2<Double>()
        if let pull {
            let far = (pull.x * pull.x + pull.y * pull.y).squareRoot()
            target = pull * (0.46 / (0.46 + far))
        }
        let stiff = pull == nil ? 46.0 : 170.0, brake = pull == nil ? 6.5 : 21.0
        let force: SIMD2<Double> = (target - light) * stiff
        let drag: SIMD2<Double> = lightSpeed * brake
        lightSpeed += (force - drag) * dt
        light += lightSpeed * dt

        let cruise = input.calm ? 0 : to == .pinwheel ? input.windSpeed * 0.085 : 0.12
        spinSpeed += (cruise - spinSpeed) * near(0.9)
        spin += spinSpeed * dt
        // Small numbers stay exact on the graphics chip. After six turns the wheel looks the same.
        if spin > 12 * .pi { spin -= 12 * .pi }
        press += (pressTarget - press) * near(12)

        bolt *= exp(-dt * 4)
        if to == .storm && !input.calm {
            nextBolt -= dt
            charge = 1 - Sky.smooth(0.05, 0.9, nextBolt)
            // Lightning often strikes twice.
            // Most of them are silent, so that the thunder stays special.
            if nextBolt < 0 { strike(Double.random(in: 0...1) < 0.35 ? 0.3 : 0); nextBolt = Double.random(in: 0...1) < 0.3 ? 0.5 : Double.random(in: 2.6...6) }
        } else {
            charge = 0
        }
        shake *= exp(-dt * 2.6)
        if to == .rain, wet > 0.6, !input.calm {
            nextShake -= dt
            if nextShake < 0 { shake = 1; hasShaken = true; nextShake = Double.random(in: 6...10) }
        }
        let isAngry = input.isHot && (to == .sun || to == .sunCloud)
        heat += ((isAngry ? 1 : 0) - heat) * near(2.2)

        wet += (input.wetness - wet) * near(5)
        let blow = input.calm ? 0 : clamp(input.windSpeed / 65) + lean * 1.1
        wind += (blow - wind) * near(5)
        cover += (clamp(input.cloudCover * 1.25) - cover) * near(5)
        ice += ((input.icy ? 1 : 0) - ice) * near(3)
        level += (input.humidity - level) * near(5)
        dial += ((input.pressure - 1013) / 28 * 2.2 - dial) * near(3)
        let k = Float(near(5))
        sky.top = Sky.blend(sky.top, input.sky.top, k)
        sky.bottom = Sky.blend(sky.bottom, input.sky.bottom, k)
        sky.daylight += (input.sky.daylight - sky.daylight) * k
    }

    private static func tilt(_ f: Form) -> Double {
        switch f {
        case .rain: return -0.16
        case .storm: return -0.06
        case .snowflake: return 0.18
        case .pinwheel: return -0.08
        case .drop: return -0.04
        case .dial: return -0.12
        default: return 0.06
        }
    }

    func uniforms(_ stage: ObjectStage, _ input: ObjectInput) -> ObjectUniforms {
        let base = Self.tilt(from) + (Self.tilt(to) - Self.tilt(from)) * Sky.smooth(0, 1, morph)
        let sway = input.calm ? 0 : sin(time * 0.6) * 0.16
        let a = input.moonPhase * 2 * .pi
        func f(_ a: Double, _ b: Double, _ c: Double, _ d: Double) -> SIMD4<Float> { .init(Float(a), Float(b), Float(c), Float(d)) }
        var u = ObjectUniforms()
        u.frame = f(stage.halfSize * 2, time, spin, morph)
        u.state = f(kick, level, dial, Double(sky.daylight))
        u.air = f(bolt, to == .rain ? min(1, wet + squeeze * 0.6) : wet, wind, cover)
        u.pose = f(Double(from.rawValue), Double(to.rawValue), yaw + sway + gone * 1.5 + sin(time * 30) * shake * 0.30, pitch + base)
        u.top = SIMD4(sky.top, 1)
        u.bottom = SIMD4(sky.bottom, 1)
        u.moon = f(sin(a), 0.12, -cos(a), 0)
        let line = stage.waterline.map { (stage.centre.y - $0) / stage.halfSize * 1.34 } ?? -99
        u.stage = f(stage.centre.x, stage.centre.y, stage.halfSize, line)
        u.fold = f(stage.pressesSideways ? squeeze : 0, stage.pressesSideways ? 0 : squeeze, ice, 0)
        u.light = f(light.x, light.y, min(1, max(0, gone)), 0)
        u.screen = f(stage.screen.x, stage.screen.y, 50 * stage.scale, stage.scale)
        u.slot = f(-1e6, stage.cutoff ?? 1e6, stage.lightsScreen ? 0 : 1, 0)
        u.mood = f(heat, charge, boltShape, 0)
        u.poke = SIMD4(finger.x, finger.y, 0.55, isLight ? 0 : Float(press))
        return u
    }
}
