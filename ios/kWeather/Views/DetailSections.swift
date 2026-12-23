import SwiftUI

/// Below the main screen: the next hour and the next ten days.
struct DetailSections: View, Equatable {
    @Environment(AppModel.self) private var model
    var reading: Reading
    var top: CGFloat = 26
    var scrollToTop: () -> Void

    /// The table shows whole days. While you move through the hours nothing in it changes, so it isn't built again.
    static func == (a: DetailSections, b: DetailSections) -> Bool {
        a.reading.forecast.fetched == b.reading.forecast.fetched && a.reading.forecast.hours.first == b.reading.forecast.hours.first
            && a.reading.unit == b.reading.unit && a.reading.sky.isBright == b.reading.sky.isBright && a.top == b.top
    }

    var body: some View {
        let f = reading.forecast, sky = reading.sky
        VStack(alignment: .leading, spacing: 28) {
            let coming = f.comingMinutes(at: model.now)
            if let peak = coming.max(), let summary = f.nextHourSummary(at: model.now) { nextHour(coming, peak: peak, summary: summary) }
            VStack(alignment: .leading, spacing: 4) {
                let low = f.days.map(\.low).min() ?? 0, high = f.days.map(\.high).max() ?? 1
                ForEach(f.days) { day in
                    Button { model.show(day: day); scrollToTop() } label: { row(day, low, high, sky) }
                        .buttonStyle(.plain)
                    if day.id != f.days.last?.id { sky.line.frame(height: 1) }
                }
            }
            Link("Weather data by \(f.sourceName)", destination: f.sourceURL).font(.footnote.weight(.medium)).frame(minHeight: 44)
        }
        .padding(.top, top)
        .padding(.bottom, 24)
    }

    private func nextHour(_ values: [Double], peak: Double, summary: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(summary).font(.headline)
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(values.indices, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 2).frame(height: max(3, CGFloat(values[i] / max(peak, 1)) * 60))
                }
            }
            .frame(height: 60, alignment: .bottom)
            .opacity(0.85)
            HStack { Text("Now"); Spacer(); Text("\(values.count / 2) min"); Spacer(); Text("\(values.count) min") }.font(.footnote)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(summary)
    }

    private func row(_ day: DayWeather, _ low: Double, _ high: Double, _ sky: Sky) -> some View {
        let span = max(high - low, 1)
        return HStack(spacing: 8) {
            Text(name(day)).lineLimit(1).minimumScaleFactor(0.7).frame(width: 54, alignment: .leading)
            ConditionIcon(condition: day.condition, isDay: true).frame(width: 38)
            VStack(spacing: 5) {
                HStack(spacing: 8) {
                    Text(day.chance >= 0.3 ? "\(Int((day.chance * 100).rounded()))%" : "").font(.footnote).lineLimit(1).minimumScaleFactor(0.7).frame(width: 42, alignment: .leading)
                    Text(model.unit.text(day.low)).lineLimit(1).minimumScaleFactor(0.7).frame(width: 40, alignment: .trailing)
                    GeometryReader { g in
                        let a = CGFloat((day.low - low) / span) * g.size.width, b = CGFloat((day.high - low) / span) * g.size.width
                        ZStack(alignment: .leading) {
                            Capsule().fill(sky.line)
                            Capsule().fill(LinearGradient(colors: [Color(Sky.rgb(0x3B9BFF)), Color(Sky.rgb(0xFFB914))], startPoint: .leading, endPoint: .trailing))
                                .frame(width: max(6, b - a)).offset(x: a)
                        }
                    }
                    .frame(height: 6)
                    Text(model.unit.text(day.high)).lineLimit(1).minimumScaleFactor(0.7).frame(width: 40, alignment: .trailing)
                }
                sunTimes(day)
            }
        }
        .fontWeight(.semibold)
        .monospacedDigit()
        .frame(minHeight: 64)
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name(day)), \(day.condition.title(isDay: true)), high \(model.unit.text(day.high)), low \(model.unit.text(day.low)), \(spokenSun(day))")
        .accessibilityAddTraits(.isButton)
    }

    /// When the sun rises and sets, below the temperatures.
    private func sunTimes(_ day: DayWeather) -> some View {
        HStack(spacing: 16) {
            Spacer(minLength: 0)
            if day.sunrise == nil && day.sunset == nil { Text("No sunrise or sunset") }
            if let rise = day.sunrise { sunTime("sunrise.fill", rise) }
            if let set = day.sunset { sunTime("sunset.fill", set) }
        }
        .font(.footnote.weight(.medium))
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .opacity(0.8)
    }

    private func sunTime(_ symbol: String, _ time: Date) -> some View {
        HStack(spacing: 4) { Image(systemName: symbol); Text(reading.time(time)) }
    }

    private func spokenSun(_ day: DayWeather) -> String {
        let parts = [day.sunrise.map { "sunrise \(reading.time($0))" }, day.sunset.map { "sunset \(reading.time($0))" }].compactMap { $0 }
        return parts.isEmpty ? "no sunrise or sunset" : parts.joined(separator: ", ")
    }

    private func name(_ day: DayWeather) -> String {
        if day.start == reading.forecast.days[reading.forecast.dayIndex(for: model.now)].start { return "Today" }
        var style = Date.FormatStyle().weekday(.abbreviated)
        style.timeZone = reading.forecast.timeZone
        return day.start.formatted(style)
    }
}

struct ConditionIcon: View {
    var condition: Condition
    var isDay: Bool
    var body: some View {
        // Small pictures of the app's own objects, so that lists and main screen match.
        Image("Icon" + condition.form(isDay: isDay).assetName)
            .resizable()
            .scaledToFit()
            .frame(width: 36, height: 36)
            .accessibilityHidden(true)
    }
}
