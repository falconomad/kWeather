import SwiftUI
import UIKit
import WidgetKit

// How a widget can move all the time
//
// A widget is a still picture. Only one thing in it lives by itself: a clock (`Text(date, style: .timer)`), which iOS
// redraws every second. So here the clocks have special fonts, in which some digits are a full square and all others are
// nothing. Such a clock is a shutter that opens and closes on time, without waking up the app.
//
// iOS gives a widget very little memory, and every clock costs a little power. So there is one sharp picture of each
// character. It is shown again a hair tilted for the sway, which costs no memory, and a blink adds a small picture of the eyes.
//
//   all the time         one quiet thing around the character: rain, snow, wind, mist, light in the rays of the sun or
//                        stars that twinkle, see Falling.swift
//   once in 10 seconds   a blink. The sleepy ones peek instead, once in 20
//   once in 20 seconds   a tiny sway to and fro that takes two seconds, only for drops and the dial: they have no weather
//
// iOS doesn't move all clocks at exactly the same moment. Without a little overlap the character would sometimes be gone
// for one frame, so every picture stays until the next one has surely arrived.

enum Beat {
    /// How long a picture waits for the next one.
    static let overlap = 0.012
}

/// A tiny sway. The movement is cut into steps of less than a pixel or two, so that it looks smooth with few clocks.
enum Sway {
    static let levels = 3, degrees = 1.1, length = 2.0

    /// How far it leans, from -1 to 1. It starts and stops softly, and the way back is a little smaller.
    static func pose(_ t: Double) -> Double {
        if t < 0.60 { return Sky.smooth(0, 0.60, t) }
        if t < 1.30 { return 1 - 1.67 * Sky.smooth(0.60, 1.30, t) }
        return -0.67 * (1 - Sky.smooth(1.30, 2.0, t))
    }

    struct Moment { var start: Double, length: Double }

    /// When each step can be seen. The key runs from -3 to 3.
    static let moments: [Int: [Moment]] = {
        var found: [Int: [Moment]] = [:], start = 0.0, level = 0
        let ticks = 1000
        for i in 1...ticks {
            let t = length * Double(i) / Double(ticks), now = i == ticks ? Int.max : Int((pose(t) * Double(levels)).rounded())
            if now != level {
                found[level, default: []].append(Moment(start: start, length: t - start))
                start = t
                level = now
            }
        }
        return found
    }()
}

/// Who is on stage. The names are those of the pictures in Characters.xcassets.
enum Cast: String {
    case sun, sunhot, suncloud, cloud, rain, drizzle, storm, snow, wind, fog, moon, mooncloud, drop, dry, dial

    var sleeps: Bool { self == .snow || self == .moon || self == .mooncloud }
    /// Clouds turn blue at night, like in the app.
    var darkensAtNight: Bool { [.cloud, .rain, .drizzle, .storm, .snow, .wind, .fog].contains(self) }
    /// Something moves around them all the time.
    var hasAir: Bool { ![.drop, .dry, .dial].contains(self) }
    /// Something falls around them.
    var isWet: Bool { [.rain, .drizzle, .storm, .snow].contains(self) }
    var shines: Bool { [.sun, .sunhot, .suncloud, .moon, .mooncloud].contains(self) }
}

extension Reading {
    func cast(_ metric: Metric) -> Cast {
        switch metric.form(self) {
        case .sun: return isHot ? .sunhot : .sun
        case .sunCloud: return .suncloud
        case .cloud: return .cloud
        case .rain: return hour.precipitation > 1.4 ? .rain : .drizzle
        case .storm: return .storm
        case .snowflake: return .snow
        case .pinwheel: return .wind
        case .fog: return .fog
        case .moon: return .moon
        case .moonCloud: return .mooncloud
        case .drop: return hour.humidity < 0.35 ? .dry : .drop
        case .dial: return .dial
        }
    }
}

enum Shutter: String {
    case once = "KWShutterOnce-Regular"      // open for one second in ten
    case rest = "KWShutterRest-Regular"      // open from two to nine
    case even = "KWShutterEven-Regular"      // open at 0, 2, 4, 6 and 8

    /// Without these fonts iOS would show real digits. Then the characters hold still instead.
    static let areReady = [Shutter.once, .rest, .even].allSatisfy { UIFont(name: $0.rawValue, size: 12)?.fontName == $0.rawValue }
}

/// One clock as a shutter. It counts from `start`, which must be in the past.
struct Blade: View {
    var shutter: Shutter
    var start: Date
    /// Looks at the tens of the seconds and not at the last digit.
    var readsTens = false

    var body: some View {
        GeometryReader { box in
            let side = max(box.size.width, box.size.height)
            // Room for eight digits, pushed to the side so that only the wanted one covers the picture.
            Text(start, style: .timer)
                .font(.custom(shutter.rawValue, fixedSize: side))
                // Nothing from outside may touch this font: a rounded design or a weight would replace it.
                .fontDesign(nil)
                .fontWeight(nil)
                .dynamicTypeSize(.large)
                .lineLimit(1)
                .multilineTextAlignment(.trailing)
                .frame(width: side * 8, height: side, alignment: .trailing)
                .offset(x: -side * (readsTens ? 6 : 7))
        }
        .clipped()
    }
}

extension View {
    /// Visible for less than a second, `at` seconds after the clock began, and again every ten seconds.
    func flash(_ clock: Date, at: Double, lasts: Double) -> some View {
        mask { Blade(shutter: .once, start: clock + at) }
            .mask { Blade(shutter: .once, start: clock + at + lasts + Beat.overlap - 1) }
    }

    /// Visible in every other round of ten seconds.
    func everyOtherTime(_ clock: Date) -> some View { mask { Blade(shutter: .even, start: clock, readsTens: true) } }
}

/// Makes a character as large as its place allows. All its pictures share one square, and only part of that is in use.
struct Spotlight<Content: View>: View {
    var cast: Cast
    @ViewBuilder var content: Content

    var body: some View {
        GeometryReader { place in
            let w = place.size.width, h = place.size.height, box = Stagebox.of[cast.rawValue] ?? CGRect(x: 0, y: 0, width: 1, height: 1)
            let side = min(w * 0.94 / box.width, h * 0.96 / box.height, min(w, h) * 1.5)
            content
                .frame(width: side, height: side)
                .offset(x: w / 2 - box.midX * side, y: h / 2 - box.midY * side)
        }
    }
}

/// The picture of a character on its square stage.
struct Picture: View {
    @Environment(\.widgetFamily) private var family
    var cast: Cast
    /// For small places in a large widget.
    var isIcon = false

    var body: some View {
        let isSmall = isIcon || [.systemSmall, .systemMedium, .accessoryRectangular].contains(family)
        Part(name: cast.rawValue + (isSmall ? "-small" : "-large"), place: Stagebox.of[cast.rawValue])
    }
}

/// An image on its part of the stage. It can be a flash, and then its shutters are no larger than the image itself.
private struct Part: View {
    struct Flash { var clock: Date, at: Double, lasts: Double }
    var name: String
    var place: CGRect?
    var flash: Flash?

    var body: some View {
        GeometryReader { stage in
            let side = min(stage.size.width, stage.size.height), box = place ?? CGRect(x: 0, y: 0, width: 1, height: 1)
            Group {
                if let flash {
                    image(box, side).flash(flash.clock, at: flash.at, lasts: flash.lasts)
                } else {
                    image(box, side)
                }
            }
            .position(x: box.midX * side, y: box.midY * side)
        }
    }

    private func image(_ box: CGRect, _ side: CGFloat) -> some View {
        Image(name)
            .resizable()
            .interpolation(.high)
            .widgetAccentedRenderingMode(.fullColor)
            .frame(width: box.width * side, height: box.height * side)
    }
}

/// The character of the app, alive.
struct LiveCharacter: View {
    @Environment(\.isLuminanceReduced) private var isDimmed
    @Environment(\.accessibilityReduceMotion) private var calm
    var cast: Cast
    /// When the round of twenty seconds began. It has to be in the past.
    var clock: Date
    var isLive = true
    var daylight: Float = 1
    /// For the moon: 0 new, 0.5 full.
    var phase: Double?
    /// For the dial: hPa.
    var pressure: Double?
    /// For the colour of what moves behind it.
    var isBright = true

    private var moves: Bool { isLive && !isDimmed && !calm && Shutter.areReady }

    var body: some View {
        Spotlight(cast: cast) { figure }
            .colorMultiply(cast.darkensAtNight ? Color(Sky.blend(SIMD3(0.62, 0.67, 0.88), .one, daylight)) : .white)
            .background { Weathering(cast: cast, clock: moves ? clock : nil, isBright: isBright) }
            // Also while iOS waits for the weather there is a character, and not a grey box.
            .unredacted()
            .accessibilityHidden(true)
    }

    private var figure: some View {
        ZStack {
            if moves && cast.hasAir {
                awake
                Sunlight(cast: cast, clock: clock)
            } else if moves {
                awake
                // Hidden during the first two of twenty seconds. It leaves a little late, when the sway has begun.
                .mask {
                    ZStack {
                        Blade(shutter: .rest, start: clock + Beat.overlap)
                        Blade(shutter: .even, start: clock + Beat.overlap - 10, readsTens: true)
                    }
                }
                sway.everyOtherTime(clock)
            } else {
                Picture(cast: cast)
            }
            if let phase { MoonShade(phase: phase) }
            if let pressure { Hand(pressure: pressure) }
        }
    }

    private var awake: some View {
        ZStack {
            Picture(cast: cast)
            if cast.sleeps { blink(at: 5.3).everyOtherTime(clock - 10) } else { blink(at: 5.3) }
        }
    }

    /// Eyelids down, closed and up again. Somebody who sleeps opens the eyes for a moment instead.
    private func blink(at start: Double) -> some View {
        let lid = cast.sleeps ? 0.12 : 0.06, closed = cast.sleeps ? 0.75 : 0.10
        return ZStack {
            eyes("-half", at: start, lasts: lid)
            eyes("-shut", at: start + lid, lasts: closed)
            eyes("-half", at: start + lid + closed, lasts: lid)
        }
    }

    private func eyes(_ state: String, at start: Double, lasts: Double) -> some View {
        Part(name: cast.rawValue + state, place: Stagebox.eyes[cast.rawValue], flash: Part.Flash(clock: clock, at: start, lasts: lasts))
    }

    /// The same picture again, a hair tilted. The pinwheel stands on its stick, everybody else turns around the middle.
    private var sway: some View {
        ZStack {
            ForEach(-Sway.levels...Sway.levels, id: \.self) { level in
                let moments = Sway.moments[level] ?? [], angle = Sway.degrees * Double(level) / Double(Sway.levels)
                ForEach(moments.indices, id: \.self) { i in
                    // The very last one waits a little longer, until the still picture is back.
                    let isLast = moments[i].start + moments[i].length > Sway.length - 0.001
                    Picture(cast: cast)
                        .rotationEffect(.degrees(angle), anchor: cast == .wind ? UnitPoint(x: 0.5, y: 0.95) : .center)
                        .flash(clock, at: moments[i].start, lasts: moments[i].length + (isLast ? Beat.overlap : 0))
                }
            }
        }
    }
}

/// The dark part of the moon.
private struct MoonShade: View {
    var phase: Double

    var body: some View {
        GeometryReader { box in
            let side = min(box.size.width, box.size.height), r = side / 2 * 0.570
            let c = CGPoint(x: side / 2, y: side / 2)
            // The border between light and dark is half an ellipse. North of the equator the moon fills from the right.
            let bulge = cos(phase * 2 * .pi) * r, waxing = phase < 0.5
            Path { p in
                for i in 0...40 {
                    let a = -Double.pi / 2 + Double(i) / 40 * .pi
                    p.addPoint(CGPoint(x: c.x - (waxing ? 1 : -1) * cos(a) * r, y: c.y + sin(a) * r))
                }
                for i in 0...40 {
                    let a = Double.pi / 2 - Double(i) / 40 * .pi
                    p.addPoint(CGPoint(x: c.x + (waxing ? 1 : -1) * cos(a) * bulge, y: c.y + sin(a) * r))
                }
                p.closeSubpath()
            }
            .fill(Color(Sky.rgb(0x26306B)).opacity(0.62))
            .blur(radius: side * 0.018)
            .clipShape(Circle().path(in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)))
        }
    }
}

private extension Path {
    mutating func addPoint(_ p: CGPoint) { if isEmpty { move(to: p) } else { addLine(to: p) } }
}

/// The hand of the pressure dial. It ends at the face, so it never covers it.
private struct Hand: View {
    var pressure: Double

    var body: some View {
        GeometryReader { box in
            let side = min(box.size.width, box.size.height), unit = side / 2.68
            Capsule()
                .fill(.white)
                .shadow(color: .black.opacity(0.18), radius: 2, y: 1)
                .frame(width: unit * 0.085, height: unit * 0.36)
                .offset(y: -unit * 0.51)
                .rotationEffect(.radians(min(2.4, max(-2.4, (pressure - 1013) / 28 * 2.2))))
                .position(x: side / 2, y: side / 2)
        }
    }
}

/// Sky, sunlight and stars behind everything.
struct Backdrop: View {
    var sky: Sky
    var cast: Cast
    /// Where the light comes from, 0...1 of the widget.
    var light = UnitPoint(x: 0.5, y: 0.35)

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(sky.top), Color(sky.bottom)], startPoint: .top, endPoint: .bottom)
            if cast.shines {
                GeometryReader { box in
                    let reach = max(box.size.width, box.size.height), isNight = sky.daylight < 0.5
                    let glow = isNight ? Color(Sky.rgb(0xB9C8FF)) : Color(Sky.rgb(0xFFF0D8))
                    RadialGradient(stops: [.init(color: glow.opacity(isNight ? 0.34 : 0.80), location: 0.08), .init(color: .white.opacity(isNight ? 0.08 : 0.34), location: 0.35), .init(color: .white.opacity(0), location: 1)],
                                   center: light, startRadius: 0, endRadius: reach * 0.75)
                }
            }
            // Between falling snow or rain, stars would look like flakes that got stuck.
            if sky.daylight < 0.5 && !cast.isWet { stars.opacity(1 - Double(sky.daylight) * 2) }
        }
    }

    private var stars: some View {
        Canvas { g, size in
            for i in 0..<34 {
                func noise(_ k: Double) -> Double { let v = sin(Double(i) * 12.9898 + k * 78.233) * 43758.5453; return v - v.rounded(.down) }
                let r = 0.5 + noise(3) * 0.8
                g.fill(Path(ellipseIn: CGRect(x: noise(1) * size.width, y: noise(2) * size.height * 0.75, width: r * 2, height: r * 2)), with: .color(.white.opacity(0.25 + 0.5 * noise(4))))
            }
        }
    }
}
