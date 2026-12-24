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
//   all the time         a slow sway to one side and back to the other, ten seconds long
//   once in 10 seconds   a blink, while it leans to the right and rests there. The sleepy ones peek instead, once in 20
//
// Nothing else moves. Rain and snow that fell in a widget always stuttered: an iPhone draws a widget at most every 50 ms
// (seen in screen recordings, iOS 27), and something that falls goes too far in that time. A slow sway doesn't. From one
// picture to the next even its outermost part goes less than half a point, so the steps can hardly be seen.
//
// All clocks change at full tenths of a second. So however many there are, iOS draws the widget ten times a second and not more.

/// The sway, cut into small steps.
enum Sway {
    static let levels = 6, degrees = 1.5, length = 10.0

    /// One picture of the sway, `level` steps from the middle, and when it can be seen.
    struct Pose: Identifiable {
        var level: Int
        var windows: [Window] = []
        var id: Int { level }
        var degrees: Double { Sway.degrees * Double(level) / Double(Sway.levels) }
    }
    struct Window { var start: Double, length: Double }

    /// Every pose stays until the next one but one has come. So there are always two, one on the other, and if a clock is
    /// late the character still never disappears.
    static let poses: [Pose] = {
        let ticks = Int(length * 10)
        func level(_ tick: Int) -> Int { Int((sin(Double(tick) / Double(ticks) * 2 * .pi) * Double(levels)).rounded()) }
        let turns = (0..<ticks).filter { level($0) != level($0 + ticks - 1) }
        var found = (-levels...levels).map { Pose(level: $0) }
        for (i, tick) in turns.enumerated() {
            let next = turns[(i + 2) % turns.count]
            var start = tick, left = (next - tick + ticks) % ticks
            // A shutter is never open for more than a second. A longer time is put together from two, with a tenth in common.
            while left > 0 {
                let piece = min(left, 9)
                found[level(tick) + levels].windows.append(Window(start: Double(start) / 10, length: Double(piece) / 10))
                if piece == left { break }
                start += piece - 1
                left -= piece - 1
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
    /// There are drops or flakes in their picture.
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
    case even = "KWShutterEven-Regular"      // open at 0, 2, 4, 6 and 8

    /// Without these fonts iOS would show real digits. Then the characters hold still instead.
    static let areReady = [Shutter.once, .even].allSatisfy { UIFont(name: $0.rawValue, size: 12)?.fontName == $0.rawValue }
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

/// Open from `at` seconds after the clock began, for less than a second, and again every ten seconds.
struct Opening: View {
    var clock: Date
    var at: Double, lasts: Double

    var body: some View {
        Blade(shutter: .once, start: clock + at).mask { Blade(shutter: .once, start: clock + at + lasts - 1) }
    }
}

extension View {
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

/// An image on its part of the stage. It can be there for a moment only, and then its shutters are no larger than the image.
private struct Part: View {
    var name: String
    var place: CGRect?
    var opening: Opening?

    var body: some View {
        GeometryReader { stage in
            let side = min(stage.size.width, stage.size.height), box = place ?? CGRect(x: 0, y: 0, width: 1, height: 1)
            Group {
                if let opening { image(box, side).mask { opening } } else { image(box, side) }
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

    private var moves: Bool { isLive && !isDimmed && !calm && Shutter.areReady }

    var body: some View {
        Spotlight(cast: cast) { figure }
            .colorMultiply(cast.darkensAtNight ? Color(Sky.blend(SIMD3(0.62, 0.67, 0.88), .one, daylight)) : .white)
            // Also while iOS waits for the weather there is a character, and not a grey box.
            .unredacted()
            .accessibilityHidden(true)
    }

    private var figure: some View {
        ZStack {
            if moves {
                // The mist around the pale sun would get lighter and darker with two pictures on each other. It holds still.
                if cast == .fog { Picture(cast: cast) }
                sway
            } else {
                Picture(cast: cast)
            }
            if let phase { MoonShade(phase: phase) }
            if let pressure { Hand(pressure: pressure) }
        }
    }

    /// The same picture again and again, each a hair more tilted. Everybody turns around the middle, only the pinwheel stands on its stick.
    private var sway: some View {
        ZStack {
            ForEach(Sway.poses) { pose in
                ZStack {
                    if cast == .fog { Picture(cast: cast).mask { Disc() } } else { Picture(cast: cast) }
                    if pose.level == Sway.levels {
                        if cast.sleeps { blink.everyOtherTime(clock) } else { blink }
                    }
                }
                .rotationEffect(.degrees(pose.degrees), anchor: cast == .wind ? UnitPoint(x: 0.5, y: 0.95) : cast == .fog ? Disc.middle : .center)
                .mask {
                    ZStack { ForEach(pose.windows.indices, id: \.self) { i in Opening(clock: clock, at: pose.windows[i].start, lasts: pose.windows[i].length) } }
                        .padding(-20)
                }
            }
        }
    }

    /// Eyelids down, closed and up again. Somebody who sleeps opens the eyes for a moment instead.
    private var blink: some View {
        let start = 2.1, closed = cast.sleeps ? 0.6 : 0.1
        // The half closed eyes stay behind the closed ones, so there is no moment without either.
        return ZStack {
            eyes("-half", at: start, lasts: closed + 0.2)
            eyes("-shut", at: start + 0.1, lasts: closed)
        }
    }

    private func eyes(_ state: String, at start: Double, lasts: Double) -> some View {
        Part(name: cast.rawValue + state, place: Stagebox.eyes[cast.rawValue], opening: Opening(clock: clock, at: start, lasts: lasts))
    }
}

/// The pale sun in the mist, without the mist.
private struct Disc: View {
    static let middle = UnitPoint(x: 0.5008, y: 0.4154)

    var body: some View {
        GeometryReader { stage in
            let side = min(stage.size.width, stage.size.height)
            Circle().frame(width: side * 0.38, height: side * 0.38).position(x: Self.middle.x * side, y: Self.middle.y * side)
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
            // No stars behind drops: a cloud full of rain leaves none.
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
