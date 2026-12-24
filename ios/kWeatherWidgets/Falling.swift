import SwiftUI

/// Rain or snow behind the character, in small even steps.
///
/// It is one line of text: many clocks and then one tall letter full of rain. The clocks show nothing, but in these fonts
/// each of them lowers the letter a little every second, and each a moment after the one before. After a full minute a
/// clock jumps back by as much as the pattern is high, which can't be seen, because the rain repeats. So one small layer
/// moves, without pictures, masks or waking up the app. `tools/fallfont.py` makes the fonts.
///
/// The text must not be turned: in a widget, unlike in an app, iOS often draws turned clocks outside their box.
struct Falling: View {
    enum Kind: String {
        case rain = "KWRain-Regular", snow = "KWSnow-Regular"
        /// Steps in a second. Each one is a clock. After each one, an iPhone waits about 50 ms before it draws the
        /// widget again (seen in screen recordings, iOS 27). With 30 steps the rain moved by one step, then by two. With 20
        /// it came just too early for every other one, and only 10 were left. So they need a little more than 50 ms.
        var steps: Int { 18 }
        /// How many times the size fits into the width.
        var width: CGFloat { self == .rain ? 1 : 2 }
        var letter: String { self == .rain ? "r" : "s" }
        var isReady: Bool { UIFont(name: rawValue, size: 12)?.fontName == rawValue }
    }
    var kind: Kind
    /// When a round of twenty seconds began, as for the character. Nothing if it holds still.
    var clock: Date?
    var isBright: Bool

    var body: some View {
        GeometryReader { box in
            // The letter reaches from three sizes above its line to four below. Its first and last part stay hidden, because
            // all clocks together move it up and down by up to one and a half sizes.
            let size = max(1, box.size.width / kind.width, box.size.height / 4)
            if kind.isReady {
                (clocks + Text(verbatim: kind.letter))
                    .font(.custom(kind.rawValue, fixedSize: size))
                    // Nothing from outside may touch this font: a rounded design or a weight would replace it.
                    .fontDesign(nil)
                    .fontWeight(nil)
                    .dynamicTypeSize(.large)
                    .lineLimit(1)
                    // When a clock begins a new minute, iOS would let the line glide back for half a second: rain that rises.
                    .contentTransition(.identity)
                    .transaction { $0.animation = nil; $0.disablesAnimations = true }
                    .foregroundStyle(colour)
                    .frame(width: size * kind.width, height: size * 7, alignment: .leading)
                    .offset(y: -size * 1.5)
                    .frame(width: box.size.width, height: box.size.height, alignment: .top)
            }
        }
        .clipped()
    }

    /// Their seconds are spread over the whole minute, so that together they hardly move the line as a whole.
    private var clocks: Text {
        guard let clock else { return Text(verbatim: "") }
        let n = kind.steps
        return (0..<n).reduce(Text(verbatim: "")) { line, i in
            line + Text(clock - Double(i * 60 / n) + Double(i) / Double(n) - 1, style: .timer)
        }
    }

    /// White can't be seen on the pale sky of a snowy day.
    private var colour: Color {
        guard isBright else { return .white.opacity(kind == .snow ? 0.85 : 0.55) }
        return kind == .snow ? Color(Sky.rgb(0x4A8BD0)).opacity(0.85) : Color(Sky.rgb(0x2F78C4)).opacity(0.6)
    }
}

/// What comes down around a character: rain from its cloud, snow everywhere. Nothing for the others.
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
                    Falling(kind: .rain, clock: clock, isBright: isBright)
                        .mask { LinearGradient(stops: [.init(color: .black, location: 0.7), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom) }
                        .frame(width: side * 0.64, height: side * 0.55)
                        .offset(x: side * 0.2, y: side * 0.42)
                }
            }
        case .snow:
            Falling(kind: .snow, clock: clock, isBright: isBright)
                .mask { LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.15), .init(color: .black, location: 0.8), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom) }
        default: EmptyView()
        }
    }
}
