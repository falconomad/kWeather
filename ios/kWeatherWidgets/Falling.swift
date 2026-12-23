import SwiftUI

/// Light snow or rain around the character. Like the blink it needs no pictures, only shapes and clocks as shutters:
/// twelve drawings take turns, six a second, and after two seconds everything has moved on to where something else began.
struct Falling: View {
    enum Kind { case drizzle, rain, snow }
    var kind: Kind
    /// When a round of twenty seconds began, as for the character.
    var clock: Date
    var isBright: Bool
    private static let count = 12, loop = 2.0

    var body: some View {
        ZStack {
            ForEach(0..<Self.count, id: \.self) { i in
                let start = clock + Double(i) * Self.loop / Double(Self.count), length = Self.loop / Double(Self.count)
                Flock(kind: kind, progress: Double(i) / Double(Self.count))
                    .fill(colour)
                    // Both are open for every other second, and together only for a sixth of one.
                    .mask { Blade(shutter: .even, start: start) }
                    .mask { Blade(shutter: .even, start: start + length + Beat.overlap - 1) }
            }
        }
    }

    /// White can't be seen on the pale sky of a snowy day.
    private var colour: Color {
        guard isBright else { return .white.opacity(kind == .snow ? 0.75 : 0.45) }
        return kind == .snow ? Color(Sky.rgb(0x6FA8DE)).opacity(0.7) : Color(Sky.rgb(0x2F78C4)).opacity(0.4)
    }
}

/// All flakes or drops at one moment. The pattern repeats every 160 points, so it has no seams in space or time.
private struct Flock: Shape {
    var kind: Falling.Kind
    /// 0...1 of the loop.
    var progress: Double
    private static let tile = 160.0

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let tile = Self.tile
        let columns = kind == .snow ? 5 : kind == .rain ? 11 : 6
        for i in 0..<columns {
            func noise(_ k: Double) -> Double { let v = sin(Double(i) * 12.9898 + k * 78.233) * 43758.5453; return v - v.rounded(.down) }
            if kind == .snow {
                // The flakes of a column follow each other. Near ones are larger and faster.
                let near = noise(1), chain = near > 0.5 ? 3 : 4
                for k in 0..<chain {
                    let y = tile * (noise(2) + (Double(k) + progress) / Double(chain)).truncatingRemainder(dividingBy: 1)
                    let x = tile * (Double(i) + 0.2 + 0.6 * noise(3)) / Double(columns) + 7 * sin(2 * .pi * (y / tile + noise(4)))
                    each(x, y, in: rect) { c, size in
                        let r = (1.1 + 1.2 * near) * size
                        p.addEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
                    }
                }
            } else {
                // Steps of the golden ratio spread the drops evenly.
                let y = tile * (Double(i) * 0.618 + 0.3 + progress).truncatingRemainder(dividingBy: 1), x = tile * (Double(i) + 0.2 + 0.6 * noise(1)) / Double(columns), length = 8 + 5 * noise(3)
                each(x, y, in: rect) { c, size in
                    let w = 1.3 * size, h = length * size
                    p.addRoundedRect(in: CGRect(x: c.x - w / 2, y: c.y - h / 2, width: w, height: h), cornerSize: CGSize(width: w / 2, height: w / 2))
                }
            }
        }
        return p
    }

    /// Every repetition of a point inside `rect`. Towards the edges things get smaller, so that nothing is cut off.
    private func each(_ x: Double, _ y: Double, in rect: CGRect, draw: (CGPoint, Double) -> Void) {
        let tile = Self.tile
        for row in -1...Int(rect.height / tile) + 1 {
            for column in -1...Int(rect.width / tile) + 1 {
                let c = CGPoint(x: x + Double(column) * tile, y: y + Double(row) * tile)
                let edge = min(c.x, rect.width - c.x, c.y, rect.height - c.y), size = Sky.smooth(2, 18, edge)
                if size > 0.05 { draw(CGPoint(x: rect.minX + c.x, y: rect.minY + c.y), size) }
            }
        }
    }
}

extension Reading {
    /// What comes down right now.
    var falling: Falling.Kind? {
        switch hour.condition {
        case .snow: return .snow
        case .rain, .storm: return hour.precipitation > 1.4 ? .rain : .drizzle
        default: return nil
        }
    }
}
