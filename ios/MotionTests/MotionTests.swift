import Foundation
import Testing
@testable import ForecastLogic

/// Plays the movement without a screen, as the stage does.
private struct Player {
    var motion = ObjectMotion(), pacing = Pacing(), input = ObjectInput(), changes = 0, seconds = 0.0

    init(_ form: Form) { input.form = form; input.wetness = 0; motion.step(1.0 / 60, input) }

    mutating func play(_ length: Double, each: (inout Player) -> Void = { _ in }) {
        let end = seconds + length - 0.0001
        while seconds < end {
            let dt = 1 / Double(pacing.rate), before = pacing.rate
            motion.step(dt, input)
            pacing.step(dt, isLively: motion.isBusy || motion.isBlinking)
            if pacing.rate != before { changes += 1 }
            seconds += dt
            each(&self)
        }
    }

    var picture: ObjectUniforms { motion.uniforms(ObjectStage(centre: .init(100, 100), halfSize: 100), input) }
}

/// How much of a form is on screen, as `share` in Object.metal.
private func share(_ form: Form, _ u: ObjectUniforms) -> Double {
    let m = Sky.smooth(0, 1, Double(u.frame.w))
    return (Int(u.pose.y) == form.rawValue ? m : 0) + (Int(u.pose.x) == form.rawValue ? 1 - m : 0)
}

@Suite struct MotionTests {
    @Test func aBounceIsTheSameAtEveryPace() {
        func bounce(_ rate: Double) -> [Float] {
            var p = Player(.cloud)
            p.motion.tap()
            return (1...20).map { _ in
                for _ in 0..<Int(rate / 10) { p.motion.step(1 / rate, p.input) }
                return p.picture.state.x
            }
        }
        let full = bounce(60)
        #expect(full.max()! > 0.2)
        for rate in [20.0, 30, 120] {
            for (a, b) in zip(full, bounce(rate)) { #expect(abs(a - b) < 0.0001) }
        }
    }

    @Test func thePaceStaysHighUntilABounceIsOver() {
        for form in Form.allCases where form != .storm && form != .pinwheel {
            var p = Player(form), wasSlow = false
            p.motion.release()
            // Away from any blink, which has a pace of its own.
            p.play(0.6)
            p.changes = 0
            p.motion.tap()
            p.play(2.4) { if $0.pacing.rate < 60, $0.motion.isBusy, $0.seconds > 0.65 { wasSlow = true } }
            #expect(p.changes <= 2, "\(form) changed its pace \(p.changes) times")
            #expect(!wasSlow)
        }
    }

    @Test func aChangeOfMindMeltsBackWithoutAJump() {
        var p = Player(.sun)
        p.input.form = .cloud
        p.play(0.3)
        #expect(share(.cloud, p.picture) > 0.1)
        p.input.form = .sun
        var last = share(.sun, p.picture)
        p.play(0.5) { q in
            let now = share(.sun, q.picture)
            #expect(now >= last - 0.0001 && now - last < 0.06)
            last = now
        }
        #expect(last == 1)
        #expect(p.motion.from == .sun && p.motion.to == .sun)
    }

    @Test func quickTabsDontQueueUp() {
        var p = Player(.sun)
        p.input.form = .cloud
        p.play(0.1)
        p.input.form = .drop
        p.play(1.4)
        #expect(p.motion.to == .drop && p.motion.morph == 1)
    }

    @Test func reduceMotionSwitchesAtOnceAndHoldsStill() {
        var p = Player(.rain)
        p.input.calm = true
        p.input.wetness = 1
        p.input.form = .dial
        p.play(0.1)
        #expect(p.motion.to == .dial && p.motion.morph == 1)
        let before = p.picture.pose
        p.play(3)
        #expect(abs(before.z - p.picture.pose.z) < 0.001)
    }

    /// Nothing may come at once after the app has been asleep.
    @Test func theClockStartsAgainAfterHours() {
        var p = Player(.sun)
        p.motion.rest()
        #expect(p.picture.frame.y > 0)
        for _ in 0..<37_000 { p.motion.step(0.05, p.input) }
        #expect(p.picture.frame.y > 1800)
        p.motion.rest()
        #expect(p.picture.frame.y == 0)
    }

    @Test func theWheelTurnsWithTheWindAndNeverJerks() {
        var p = Player(.pinwheel)
        p.input.windSpeed = 10
        p.play(6)
        var angle = Double(p.picture.frame.z), speed = 0.85 / 60
        p.input.windSpeed = 60
        for _ in 0..<480 {
            p.motion.step(1.0 / 60, p.input)
            let now = Double(p.picture.frame.z), full = 12 * Double.pi
            let step = (now - angle + full).truncatingRemainder(dividingBy: full)
            #expect(abs(step - speed) < 0.002)
            speed = step
            angle = now
        }
        #expect(abs(speed * 60 - 60 * 0.085) < 0.05)
    }
}

@Suite struct PacingTests {
    private func settle(_ p: inout Pacing, _ seconds: Double = 1, lively: Bool = false, scrolling: Bool = false, falling: Bool = false) -> Int {
        for _ in 0..<Int(seconds * 60) { p.step(1.0 / 60, isLively: lively, isScrolling: scrolling, isFalling: falling) }
        return p.rate
    }

    @Test func movementGetsSixtyAndRestThirty() {
        var p = Pacing()
        #expect(settle(&p, lively: true) == 60)
        #expect(settle(&p) == 30)
        #expect(settle(&p, falling: true) == 60)
    }

    @Test func aPhoneOnTheTableSlowsDownUntilItIsTouched() {
        var p = Pacing()
        #expect(settle(&p, 46) == 20)
        #expect(settle(&p, lively: true) == 30)
        p.wake()
        #expect(settle(&p, lively: true) == 60)
    }

    @Test func savingEnergyHalvesThePaceButNeverUnderAFinger() {
        var p = Pacing()
        p.isLowPower = true
        #expect(settle(&p, lively: true) == 30)
        #expect(settle(&p) == 20)
        #expect(settle(&p, scrolling: true) == 60)
    }

    @Test func aHotPhoneAlsoDrawsFewerPixels() {
        var p = Pacing()
        #expect(p.sharpest(native: 3) == 3 && p.maySharpen)
        p.heat = .fair
        #expect(p.sharpest(native: 3) == 3 && !p.maySharpen)
        #expect(settle(&p, lively: true) == 60)
        p.heat = .serious
        #expect(p.sharpest(native: 3) == 2.5)
        #expect(settle(&p, lively: true) == 30)
        p.heat = .critical
        #expect(p.sharpest(native: 3) == 2 && p.sharpest(native: 2) == 2)
    }

    private func follow(_ p: inout Pacing, _ seconds: Double = 1, touched: Bool = false, busy: Bool = false, still: Bool = false, scrolling: Bool = false, fastest: Int = 120) -> Int {
        for _ in 0..<Int(seconds * 60) { p.stepFigure(1.0 / 60, isTouched: touched, isBusy: busy, isStill: still, isScrolling: scrolling, fastest: fastest) }
        return p.figureRate
    }

    @Test func theCharacterSwaysAtSixtyHoweverLongNobodyTouchesIt() {
        var p = Pacing()
        #expect(follow(&p) == 60)
        _ = settle(&p, 60)
        #expect(p.isResting && follow(&p) == 60)
        #expect(follow(&p, busy: true) == 60)
        #expect(follow(&p, still: true) == 30)
    }

    @Test func aFingerGetsTheFullPaceUntilTheSwingIsOver() {
        var p = Pacing()
        #expect(follow(&p, touched: true) == 120)
        #expect(follow(&p, busy: true) == 120)
        #expect(follow(&p, 0.2) == 120)
        #expect(follow(&p, 0.2) == 60)
        #expect(follow(&p, touched: true, scrolling: true) == 60)
        #expect(follow(&p, touched: true, fastest: 60) == 60)
    }

    @Test func theCharacterSlowsDownToSaveEnergy() {
        var p = Pacing()
        p.isLowPower = true
        #expect(follow(&p, touched: true) == 30)
        p.isLowPower = false
        p.heat = .serious
        #expect(follow(&p, touched: true) == 30)
        p.heat = .nominal
        #expect(follow(&p, touched: true) == 120)
    }

    @Test func aSlowChipLosesTheHighestPaceForLongerEachTime() {
        var p = Pacing()
        func draw(_ seconds: Double, _ count: Int, canBeCheaper: Bool = false) { for _ in 0..<count { p.figureTook(seconds, canBeCheaper: canBeCheaper) } }
        #expect(follow(&p, touched: true) == 120)
        draw(0.009, 23)
        draw(0.004, 1)
        draw(0.009, 23)
        #expect(follow(&p, touched: true) == 120)
        draw(0.009, 24)
        #expect(follow(&p, 29, touched: true) == 60)
        #expect(follow(&p, 2, touched: true) == 120)
        draw(0.009, 24)
        #expect(follow(&p, 59, touched: true) == 60)
        // Less sharp comes before slower.
        draw(0.02, 200, canBeCheaper: true)
        #expect(follow(&p, 0.1) == 60)
        draw(0.02, 60)
        #expect(follow(&p, 0.1) == 30)
    }

    @Test func aSlowChipGivesUpTheExtraDropsForLongerEachTime() {
        var p = Pacing()
        func afford(_ seconds: Double) -> Bool { p.affordsDrops(chip: seconds) }
        func wait(_ seconds: Double) { _ = settle(&p, seconds) }
        let fast = 0.004, slow = 0.012
        var answers = [afford(fast), afford(slow)]
        wait(29)
        answers.append(afford(fast))
        wait(2)
        answers += [afford(fast), afford(slow)]
        wait(31)
        answers.append(afford(fast))
        #expect(answers == [true, false, false, true, false, false])
    }
}

@Suite struct SkyFlowTests {
    private func weather(_ falling: Int, snow: Bool = false, wind: Double = 10, stars: Double = 0) -> SkyParticles {
        var p = SkyParticles()
        p.falling = falling; p.isSnow = snow; p.wind = wind; p.stars = stars
        return p
    }

    @Test func theFirstWeatherIsThereAtOnce() {
        var f = SkyFlow()
        f.step(0.016, toward: weather(40, stars: 0.5))
        #expect(f.rain == 40 && f.snow == 0 && f.stars == 0.5 && f.wind == 10)
    }

    @Test func rainTurnsIntoSnowOneFlakeAfterTheOther() {
        var f = SkyFlow()
        f.step(0.016, toward: weather(80))
        var rain = f.rain, snow = f.snow
        for _ in 0..<180 {
            f.step(1.0 / 60, toward: weather(60, snow: true, wind: 50))
            #expect(rain - f.rain < 5 && f.snow - snow < 5)
            rain = f.rain; snow = f.snow
        }
        #expect(f.rain == 0 && f.snow == 60 && f.wind > 49)
    }

    @Test func itEndsExactlyDrySoThatDrawingCanStop() {
        var f = SkyFlow()
        f.step(0.016, toward: weather(80, stars: 1))
        for _ in 0..<180 { f.step(1.0 / 60, toward: weather(0)) }
        #expect(f.isEmpty)
    }

    @Test func nothingFallsWithReduceMotion() {
        var f = SkyFlow()
        f.step(0.016, toward: weather(80, stars: 1))
        f.step(0.016, toward: weather(80, stars: 1), calm: true)
        #expect(!f.isFalling && f.stars == 1)
    }
}
