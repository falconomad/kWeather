import SwiftUI

/// A pattern that moves all the time, in small even steps: rain, snow, or stripes to use as a mask.
///
/// It is one line of text: many clocks and then one tall letter with the pattern. The clocks show nothing, but in these fonts
/// each of them moves the letter up or down a little every second, and each a moment after the one before. After a few
/// minutes a clock jumps back by as much as the pattern is high, which can't be seen, because the pattern repeats. So one
/// small layer moves, without pictures or waking up the app. `tools/fallfont.py` makes the fonts.
///
/// How many steps: an iPhone draws a widget no more often than every 50 ms (seen in screen recordings, iOS 27). If less than
/// two steps come in that time it often misses one, and the movement stutters: that was so with 18 and with 20 steps a second.
/// With 30 it drew every 50 ms, but showed one step, then two. With 40 it is always two. What moves slowly needs only 10.
/// Twenty pictures a second are all there is, so nothing may go far from one to the next: about a point.
///
/// The text must not be turned: in a widget, unlike in an app, iOS often draws turned clocks outside their box.
struct Falling: View {
    enum Kind: String {
        case rain = "r", gusts = "w", snow = "s", bands = "b"
        var font: String {
            switch self {
            case .rain, .gusts: return "KWRain-Regular"
            case .snow: return "KWSnow-Regular"
            case .bands: return "KWCalm-Regular"
            }
        }
        var isSlow: Bool { self == .bands }
        /// Steps in a second. Each one is a clock.
        var steps: Int { isSlow ? 10 : 40 }
        /// After how many seconds a clock starts again. As in `fallfont.py`.
        var round: Int { 300 }
        /// How many times the size fits into the width.
        var width: CGFloat { self == .snow ? 2 : 1 }
        var isReady: Bool { UIFont(name: font, size: 12)?.fontName == font }
    }
    var kind: Kind
    /// When a round of twenty seconds began, as for the character. Nothing if it holds still.
    var clock: Date?

    var body: some View {
        GeometryReader { box in
            // The letter reaches from three sizes above its line to four below. Its first and last part stay hidden, because
            // all clocks together move it up and down by up to one and a half sizes.
            let size = max(1, box.size.width / kind.width, box.size.height / 4)
            if kind.isReady {
                (clocks + Text(verbatim: kind.rawValue))
                    .font(.custom(kind.font, fixedSize: size))
                    // Nothing from outside may touch this font: a rounded design or a weight would replace it.
                    .fontDesign(nil)
                    .fontWeight(nil)
                    .dynamicTypeSize(.large)
                    .lineLimit(1)
                    // When a clock begins a new minute, iOS would let the line glide back for half a second: rain that rises.
                    .contentTransition(.identity)
                    .transaction { $0.animation = nil; $0.disablesAnimations = true }
                    .frame(width: size * kind.width, height: size * 7, alignment: .leading)
                    .offset(y: -size * 1.5)
                    .frame(width: box.size.width, height: box.size.height, alignment: .top)
            }
        }
        .clipped()
    }

    /// Their seconds are spread over the whole round, so that together they hardly move the line as a whole.
    private var clocks: Text {
        guard let clock else { return Text(verbatim: "") }
        let n = kind.steps, round = Double(kind.round)
        return (0..<n).reduce(Text(verbatim: "")) { line, i in
            line + Text(clock - (Double(i) * round - Double(i)) / Double(n) - 1, style: .timer)
        }
    }
}

/// What moves around a character, one quiet thing for each weather. Behind it, only the sunlight is in front, see `Sunlight`. Nothing at all for drops and the dial.
struct Weathering: View {
    var cast: Cast
    var clock: Date?
    var isBright: Bool

    var body: some View {
        switch cast {
        case .rain, .drizzle, .storm:
            Spotlight(cast: cast) {
                GeometryReader { stage in
                    let side = stage.size.width
                    // It begins behind the cloud and fades out where the ground would be.
                    Falling(kind: .rain, clock: clock)
                        .foregroundStyle(isBright ? Self.blue.opacity(0.55) : .white.opacity(0.5))
                        .mask { LinearGradient(stops: [.init(color: .black, location: 0.7), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom) }
                        .frame(width: side * 0.64, height: side * 0.55)
                        .offset(x: side * 0.2, y: side * 0.42)
                }
            }
        case .snow:
            Falling(kind: .snow, clock: clock)
                // White can't be seen on the pale sky of a snowy day.
                .foregroundStyle(isBright ? Color(Sky.rgb(0x4A8BD0)).opacity(0.85) : .white.opacity(0.85))
                .mask { LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.15), .init(color: .black, location: 0.8), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom) }
        default:
            // A still picture needs nothing of this: dashes that hang in the air would only look like dirt.
            if let clock, cast.hasAir, Sunlight.of[cast] == nil { air(clock) }
        }
    }

    private static let blue = Color(Sky.rgb(0x2F78C4))

    @ViewBuilder private func air(_ clock: Date) -> some View {
        switch cast {
        case .moon, .mooncloud:
            // A few larger stars. One after the other gets dim for a while.
            ZStack {
                Stars().opacity(0.35)
                Stars().mask { Falling(kind: .bands, clock: clock) }
            }
        case .wind:
            Lines(lines: Lines.wind, thickness: 1.2).foregroundStyle(isBright ? Self.blue.opacity(0.5) : .white.opacity(0.6))
                .mask { Falling(kind: .gusts, clock: clock) }
                .mask { edges(.horizontal, 0.2) }
        default:
            Lines(lines: cast == .fog ? Lines.mist : Lines.breeze, thickness: cast == .fog ? 2.5 : 1.5).foregroundStyle(.white.opacity(isBright ? 0.75 : 0.4))
                .mask { Falling(kind: .bands, clock: clock) }
                .mask { edges(.horizontal, 0.2) }
        }
    }

    /// Fades out at both ends.
    private func edges(_ axis: Axis, _ part: Double) -> some View {
        LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: part), .init(color: .black, location: 1 - part), .init(color: .clear, location: 1)],
                       startPoint: axis == .vertical ? .top : .leading, endPoint: axis == .vertical ? .bottom : .trailing)
    }
}

/// Level lines. Slanted stripes that pass over them uncover a piece of each, and that piece runs along the line.
private struct Lines: View {
    /// Height, beginning and end of each, in parts of the box.
    static let wind: [SIMD3<Double>] = [[0.13, 0.10, 0.92], [0.36, 0.00, 0.80], [0.63, 0.10, 1.00], [0.88, 0.00, 0.80]]
    static let mist: [SIMD3<Double>] = [[0.20, 0.00, 1.00], [0.47, 0.06, 1.00], [0.72, 0.00, 0.90], [0.95, 0.12, 1.00]]
    static let breeze: [SIMD3<Double>] = [[0.10, 0.00, 0.90], [0.94, 0.10, 1.00]]
    var lines: [SIMD3<Double>]
    var thickness: CGFloat

    var body: some View {
        Canvas { g, size in
            for l in lines {
                let r = CGRect(x: l.y * size.width, y: l.x * size.height - thickness / 2, width: (l.z - l.y) * size.width, height: thickness)
                g.fill(Path(roundedRect: r, cornerRadius: thickness / 2), with: .foreground)
            }
        }
    }
}

/// The stars near the moon that twinkle.
private struct Stars: View {
    static let all: [SIMD3<Double>] = [[0.06, 0.16, 1.1], [0.20, 0.04, 0.8], [0.40, 0.08, 1.0], [0.93, 0.44, 1.1], [0.03, 0.56, 0.9], [0.12, 0.86, 1.0], [0.88, 0.82, 0.8], [0.97, 0.68, 1.0], [0.62, 0.03, 0.8]]

    var body: some View {
        Canvas { g, size in
            for s in Self.all { g.fill(Path(ellipseIn: CGRect(x: s.x * size.width - s.z, y: s.y * size.height - s.z, width: s.z * 2, height: s.z * 2)), with: .color(.white)) }
        }
    }
}

/// Light that runs through the rays of the sun, as in the app. The rays are lit up where a slanted band passes over them.
struct Sunlight: View {
    /// The ring of rays on the stage: its middle, and how far away from it the rays begin and end.
    struct Ring { var x, y, from, to: Double; var start = 0.0, part = 1.0 }
    static let of: [Cast: Ring] = [
        .sun: Ring(x: 0.5, y: 0.5, from: 0.200, to: 0.345),
        .sunhot: Ring(x: 0.5, y: 0.5, from: 0.200, to: 0.345),
        // The cloud covers the others.
        .suncloud: Ring(x: 0.622, y: 0.387, from: 0.160, to: 0.270, start: 188, part: 215.0 / 360),
    ]
    var cast: Cast
    var clock: Date

    var body: some View {
        if let ring = Self.of[cast] {
            GeometryReader { stage in
                let side = min(stage.size.width, stage.size.height), across = (ring.from + ring.to) * side
                Color(Sky.rgb(0xFFF7CC)).opacity(cast == .sunhot ? 0.3 : 0.45)
                    .mask { Picture(cast: cast) }
                    .mask {
                        Circle().trim(from: 0, to: ring.part)
                            .stroke(lineWidth: (ring.to - ring.from) * side)
                            .rotationEffect(.degrees(ring.start))
                            .frame(width: across, height: across)
                            .position(x: ring.x * side, y: ring.y * side)
                    }
                    .mask { Falling(kind: .bands, clock: clock) }
            }
        }
    }
}
