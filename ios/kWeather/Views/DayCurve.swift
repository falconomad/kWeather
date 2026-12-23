import SwiftUI

/// The day as one line. Drag along it to move through time.
struct DayCurve: View {
    @Environment(AppModel.self) private var model
    var reading: Reading
    private let inset: CGFloat = 14, top: CGFloat = 10, base: CGFloat = 66
    /// Whether this drag moves through the day. Nil until its direction is clear.
    @State private var isScrubbing: Bool?
    @State private var numbers = DayNumbers()

    var body: some View {
        let metric = model.metric, day = reading.day, sky = reading.sky
        let _ = numbers.update(reading, metric)
        let levels = numbers.levels, range = numbers.range

        GeometryReader { geo in
            let plot = Plot(width: geo.size.width, inset: inset, top: top, base: base, range: range)
            let hour = model.hourOfDay
            let handle: CGFloat = metric == .rain ? base : plot.y(numbers.value(at: hour))

            ZStack(alignment: .topLeading) {
                DayPlot(numbers: numbers, key: numbers.key, plot: plot, ink: sky.ink, isBright: sky.isBright, timeZone: reading.forecast.timeZone).equatable()
                Rectangle().frame(width: 1.5, height: max(0, 74 - handle)).opacity(0.5)
                    .position(x: plot.x(hour), y: (74 + handle) / 2)
                Circle().fill(Color(sky.bottom)).overlay(Circle().strokeBorder(sky.ink, lineWidth: 4))
                    .frame(width: 22, height: 22)
                    .position(x: plot.x(hour), y: handle)
            }
            .contentShape(.rect)
            // Up and down scrolls the page, also when the finger starts here. Sideways moves through the day.
            .simultaneousGesture(DragGesture(minimumDistance: 6).onChanged { g in
                if isScrubbing == nil { isScrubbing = abs(g.translation.width) > abs(g.translation.height) }
                if isScrubbing == true { scrub(to: g.location.x, plot) }
            }.onEnded { _ in isScrubbing = nil })
            .onTapGesture(coordinateSpace: .local) { point in scrub(to: point.x, plot) }
        }
        .sensoryFeedback(.selection, trigger: model.isPlaying ? -1 : Int(model.hourOfDay))
        // Every hour is a note, and its height is the height of the curve. Play the day and you hear its melody.
        .onChange(of: Int(model.hourOfDay)) { _, hour in
            guard !model.isNow, levels.indices.contains(hour) else { return }
            let span = max(range.upperBound - range.lowerBound, 0.001)
            SoundBox.shared.playNote((levels[hour] - range.lowerBound) / span)
        }
        .accessibilityElement()
        .accessibilityLabel("Time of day")
        .accessibilityValue("\(reading.time(model.date)), \(metric.value(reading)) \(metric.unit ?? "")")
        .accessibilityAdjustableAction { model.scrub(to: model.hourOfDay + ($0 == .increment ? 1 : -1)) }
    }

    private func scrub(to x: CGFloat, _ plot: Plot) {
        let quarter = (Double((x - inset) / plot.step) * 4).rounded() / 4
        // Many touches fall into the same quarter of an hour. Only a new one is worth a new picture.
        if abs(quarter - model.hourOfDay) > 0.01 || model.isNow { model.scrub(to: quarter) }
    }
}

/// Turns hours and levels into points on screen.
private struct Plot: Equatable {
    var width: CGFloat, inset: CGFloat, top: CGFloat, base: CGFloat
    var range: ClosedRange<Double>
    var step: CGFloat { (width - inset * 2) / 24 }
    func x(_ hour: Double) -> CGFloat { inset + CGFloat(hour) * step }
    func y(_ level: Double) -> CGFloat {
        let share = (level - range.lowerBound) / (range.upperBound - range.lowerBound)
        return base - CGFloat(share) * (base - top)
    }
}

/// The numbers behind the curve of one day. They stay the same while you move through its hours.
private final class DayNumbers {
    struct Key: Equatable { var day: Date, metric: Metric, fetched: Date, first: HourWeather? }
    private(set) var key: Key?
    private(set) var hours: [HourWeather] = [], levels: [Double] = [], slopes: [Double] = [], range = 0.0...1.0

    func update(_ r: Reading, _ metric: Metric) {
        let new = Key(day: r.day.start, metric: metric, fetched: r.forecast.fetched, first: r.forecast.hours.first)
        guard new != key else { return }
        key = new
        hours = (0...24).compactMap { r.forecast.hour(at: r.day.start.addingTimeInterval(Double($0) * 3600)) }
        levels = hours.map { metric.level($0, day: r.day) }
        range = metric.range(levels)
        slopes = Self.slopes(levels)
    }

    func value(at hour: Double) -> Double {
        let list = levels, tilt = slopes
        guard list.count > 1 else { return list.first ?? 0 }
        let i = min(max(Int(hour), 0), list.count - 2), t = min(1, hour - Double(i))
        // The same curve as the line, so the handle always sits on it.
        let a = list[i], b = list[i + 1], s = 1 - t
        let c1 = a + tilt[i] / 3, c2 = b - tilt[i + 1] / 3
        let start = s * s * s * a + 3 * s * s * t * c1
        let end = 3 * s * t * t * c2 + t * t * t * b
        return start + end
    }

    /// How steep the curve is at each hour. It is flat only at peaks and dips, so it flows without steps,
    /// and it never swings past the real values.
    private static func slopes(_ list: [Double]) -> [Double] {
        guard list.count > 1 else { return list.map { _ in 0 } }
        let steps = zip(list.dropFirst(), list).map { $0 - $1 }
        return list.indices.map { i -> Double in
            if i == 0 { return steps[0] }
            if i == list.count - 1 { return steps[i - 1] }
            let before = steps[i - 1], after = steps[i]
            guard before * after > 0 else { return 0 }
            return 2 * before * after / (before + after)
        }
    }
}

/// Everything about the curve that stands still. It is only drawn again for another day, measure or colour.
private struct DayPlot: View, Equatable {
    var numbers: DayNumbers
    var key: DayNumbers.Key?
    var plot: Plot
    var ink: Color
    var isBright: Bool
    var timeZone: TimeZone

    static func == (a: DayPlot, b: DayPlot) -> Bool { a.key == b.key && a.plot == b.plot && a.isBright == b.isBright }

    var body: some View {
        let metric = key?.metric ?? .weather
        ZStack(alignment: .topLeading) {
            if metric == .weather || metric == .rain { bars(numbers.hours, plot, metric) }
            if metric == .sunMoon { horizon(plot) }
            if metric != .rain { line(numbers.levels, plot) }
            ForEach([0, 6, 12, 18], id: \.self) { h in
                Text(label(h)).font(.footnote.weight(.medium)).monospacedDigit().fixedSize()
                    .position(x: h == 0 ? plot.inset + 10 : plot.x(Double(h)), y: 86)
            }
        }
    }

    private func bars(_ hours: [HourWeather], _ plot: Plot, _ metric: Metric) -> some View {
        ForEach(0..<min(24, hours.count), id: \.self) { i in
            let mm = hours[i].precipitation, large = metric == .rain
            let height: CGFloat = large ? max(3, plot.base - plot.y(mm)) : min(16, 4 + CGFloat(mm) * 3)
            let colour = large ? ink.opacity(mm >= 0.05 ? 0.85 : 0.25) : Color(Sky.rgb(0x1F7BFF)).opacity(0.65)
            if large || mm >= 0.1 {
                RoundedRectangle(cornerRadius: 3).fill(colour)
                    .frame(width: max(2, plot.step - 3), height: height)
                    .offset(x: plot.x(Double(i)) + 1.5, y: (large ? plot.base : 72) - height)
            }
        }
    }

    private func horizon(_ plot: Plot) -> some View {
        Path { p in
            p.move(to: CGPoint(x: plot.inset, y: plot.y(0)))
            p.addLine(to: CGPoint(x: plot.width - plot.inset, y: plot.y(0)))
        }
        .stroke(style: StrokeStyle(lineWidth: 1, dash: [2, 5]))
        .opacity(0.6)
    }

    private func line(_ levels: [Double], _ plot: Plot) -> some View {
        let tilt = numbers.slopes, third = plot.step / 3
        return Path { p in
            for (i, level) in levels.enumerated() {
                let to = CGPoint(x: plot.x(Double(i)), y: plot.y(level))
                if i == 0 { p.move(to: to); continue }
                let from = CGPoint(x: plot.x(Double(i - 1)), y: plot.y(levels[i - 1]))
                p.addCurve(to: to, control1: CGPoint(x: from.x + third, y: plot.y(levels[i - 1] + tilt[i - 1] / 3)),
                           control2: CGPoint(x: to.x - third, y: plot.y(level - tilt[i] / 3)))
            }
        }
        .stroke(style: StrokeStyle(lineWidth: 3, lineCap: .round))
    }

    private func label(_ hour: Int) -> String {
        var style = Date.FormatStyle().hour()
        style.timeZone = timeZone
        return (key?.day ?? .now).addingTimeInterval(Double(hour) * 3600).formatted(style)
    }
}
