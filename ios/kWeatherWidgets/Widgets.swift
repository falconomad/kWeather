import AppIntents
import SwiftUI
import WidgetKit

@main
struct KWeatherWidgets: WidgetBundle {
    var body: some Widget {
        NowWidget()
        HoursWidget()
        RainWidget()
        MeasureWidget()
        PairWidget()
        LockWidget()
    }
}

/// Small, medium and large, and on iOS 27 the tall one that fills a whole page, made for the open iPhone Duo.
private let allSizes: [WidgetFamily] = {
    var list: [WidgetFamily] = [.systemSmall, .systemMedium, .systemLarge]
    #if IPHONE_DUO
    if #available(iOS 27.0, *) { list.append(.systemExtraLargePortrait) }
    #endif
    return list
}()

// MARK: Now: how is it outside?

struct NowWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "now", intent: WeatherIntent.self, provider: WeatherProvider<WeatherIntent>()) { NowView(entry: $0) }
            .configurationDisplayName("Now")
            .description("The weather in person. Tap it for a trick.")
            .supportedFamilies(allSizes)
            .contentMarginsDisabled()
    }
}

struct NowView: View {
    @Environment(\.widgetFamily) private var family
    var entry: WeatherEntry<WeatherIntent>

    var body: some View {
        Page(entry: entry, metric: .weather, light: lamp) { r in
            switch family {
            case .systemSmall: small(r)
            case .systemMedium: medium(r)
            case .systemLarge: large(r)
            default: tall(r)
            }
        }
    }

    /// Where the character is, because the light comes from there.
    private var lamp: UnitPoint {
        switch family {
        case .systemSmall: return UnitPoint(x: 0.5, y: 0.36)
        case .systemMedium: return UnitPoint(x: 0.22, y: 0.5)
        case .systemLarge: return UnitPoint(x: 0.29, y: 0.25)
        default: return UnitPoint(x: 0.5, y: 0.3)
        }
    }

    private func small(_ r: Reading) -> some View {
        VStack(spacing: 0) {
            Player(entry: entry, reading: r, metric: .weather).padding(.top, 8)
            Big(text: r.unit.text(r.hour.temperature), size: 46)
        }
        .padding(.bottom, 10)
    }

    private func medium(_ r: Reading) -> some View {
        Long(reading: r) {
            Player(entry: entry, reading: r, metric: .weather)
        } words: {
            Big(text: r.unit.text(r.hour.temperature), size: 46).layoutPriority(1)
            Words(text: Metric.weather.quip(r))
        }
    }

    private func large(_ r: Reading) -> some View { Spacious(entry: entry, reading: r) }

    private func tall(_ r: Reading) -> some View {
        VStack(spacing: 0) {
            Player(entry: entry, reading: r, metric: .weather)
            Big(text: r.unit.text(r.hour.temperature), size: 104)
            Text(Metric.weather.quip(r)).font(.system(.title3, design: .rounded).bold()).lineLimit(1).minimumScaleFactor(0.8)
            Facts(reading: r).padding(.top, 12)
            HourLine(reading: r, count: 12).frame(height: 66).padding(.vertical, 12)
            HStack(spacing: 0) {
                ForEach(r.forecast.days.dropFirst(r.forecast.dayIndex(for: r.hour.date) + 1).prefix(4)) { day in
                    VStack(spacing: 2) {
                        Text(r.dayName(day)).font(.system(.footnote, design: .rounded).weight(.semibold))
                        still(Reading.cast(of: day)).frame(width: 56, height: 48)
                        Text(r.unit.text(day.high)).font(.system(.subheadline, design: .rounded).bold()).monospacedDigit()
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(18)
    }
}

extension Reading {
    static func cast(of day: DayWeather) -> Cast {
        switch day.condition {
        case .clear: return day.high >= 32 ? .sunhot : .sun
        case .partly: return .suncloud
        case .cloudy: return .cloud
        case .rain: return .drizzle
        case .storm: return .storm
        case .snow: return .snow
        case .wind: return .wind
        case .fog: return .fog
        }
    }
}

// MARK: Hours: what comes next?

struct HoursWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "hours", intent: WeatherIntent.self, provider: WeatherProvider<WeatherIntent>()) { HoursView(entry: $0) }
            .configurationDisplayName("Next hours")
            .description("How the next twelve hours will go.")
            .supportedFamilies([.systemMedium])
            .contentMarginsDisabled()
    }
}

struct HoursView: View {
    var entry: WeatherEntry<WeatherIntent>

    var body: some View {
        Page(entry: entry, metric: .weather, light: UnitPoint(x: 0.16, y: 0.36)) { r in
            VStack(spacing: 4) {
                HStack(spacing: 8) {
                    Player(entry: entry, reading: r, metric: .weather).frame(width: 78, height: 78)
                    VStack(alignment: .leading, spacing: 0) {
                        Big(text: r.unit.text(r.hour.temperature), size: 38)
                        Text(Metric.weather.headline(r)).font(.system(.subheadline, design: .rounded).bold()).lineLimit(1).minimumScaleFactor(0.75)
                    }
                    Spacer(minLength: 0)
                }
                HourLine(reading: r, count: 12)
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
        }
    }
}

// MARK: Rain: do I need an umbrella?

struct RainWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "rain", intent: WeatherIntent.self, provider: WeatherProvider<WeatherIntent>()) { RainView(entry: $0) }
            .configurationDisplayName("Umbrella")
            .description("When rain or snow starts and stops.")
            .supportedFamilies([.systemSmall, .systemMedium])
            .contentMarginsDisabled()
    }
}

struct RainView: View {
    @Environment(\.widgetFamily) private var family
    var entry: WeatherEntry<WeatherIntent>

    var body: some View {
        Page(entry: entry, metric: .rain, light: family == .systemSmall ? UnitPoint(x: 0.5, y: 0.34) : UnitPoint(x: 0.22, y: 0.5)) { r in
            let answer = r.umbrella
            if family == .systemSmall {
                VStack(spacing: 0) {
                    player(r, answer.isWet).padding(.top, 8)
                    Big(text: answer.big, size: 34)
                    Text(answer.small).font(.system(.footnote, design: .rounded).bold()).lineLimit(1).minimumScaleFactor(0.8)
                }
                .padding(.bottom, 12).padding(.horizontal, 10)
            } else {
                Long(reading: r, showsRain: true) {
                    player(r, answer.isWet)
                } words: {
                    Big(text: answer.big, size: 35).layoutPriority(1)
                    Words(text: answer.small)
                }
            }
        }
    }

    /// The rain cloud when it matters, otherwise whoever is out there.
    private func player(_ r: Reading, _ isWet: Bool) -> some View {
        let isSnow = r.hour.condition == .snow || r.hour.temperature < 1
        return Player(entry: entry, reading: r, metric: .weather, cast: isWet && r.hour.condition != .storm ? (isSnow ? .snow : r.hour.precipitation > 1.4 ? .rain : .drizzle) : nil)
    }
}

// MARK: Measure: one number and its character

struct MeasureWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "measure", intent: MeasureIntent.self, provider: WeatherProvider<MeasureIntent>()) { MeasureView(entry: $0) }
            .configurationDisplayName("One measure")
            .description("Wind, UV, humidity, visibility, pressure, or sun and moon.")
            .supportedFamilies([.systemSmall])
            .contentMarginsDisabled()
    }
}

struct MeasureView: View {
    var entry: WeatherEntry<MeasureIntent>

    var body: some View {
        let metric = entry.choice.measure.metric
        Page(entry: entry, metric: metric, light: UnitPoint(x: 0.5, y: 0.34)) { r in
            VStack(spacing: 0) {
                Player(entry: entry, reading: r, metric: metric).padding(.top, 8)
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Big(text: metric.value(r), size: 32)
                    if let unit = metric.unit { Text(unit).font(.system(.footnote, design: .rounded).bold()) }
                }
                Text(metric.quip(r))
                    .font(.system(.footnote, design: .rounded).bold()).lineLimit(1).minimumScaleFactor(0.7)
            }
            .padding(.bottom, 12).padding(.horizontal, 10)
        }
    }
}

// MARK: Now and tomorrow: a pair

/// Two of these belong side by side, best across the fold of an open iPhone Duo: today on the left, tomorrow on the right.
/// Each has its own character, which stays where it is.
struct PairWidget: Widget {
    var body: some WidgetConfiguration {
        // The kind keeps its old name, so that widgets already on a Home Screen stay there.
        AppIntentConfiguration(kind: "friend", intent: SideIntent.self, provider: WeatherProvider<SideIntent>()) { PairView(entry: $0) }
            .configurationDisplayName("Now and tomorrow")
            .description("Add it twice, side by side: one for now, one for tomorrow. Made for the fold of iPhone Duo.")
            .supportedFamilies(allSizes)
            .contentMarginsDisabled()
    }
}

struct PairView: View {
    @Environment(\.widgetFamily) private var family
    var entry: WeatherEntry<SideIntent>
    private var isTomorrow: Bool { entry.choice.side == .right }

    var body: some View {
        Page(entry: shown, metric: .weather, light: family == .systemSmall ? UnitPoint(x: 0.5, y: 0.3) : UnitPoint(x: family == .systemMedium ? 0.22 : 0.27, y: family == .systemMedium ? 0.5 : 0.25)) { r in
            switch family {
            case .systemSmall:
                VStack(spacing: 0) {
                    Player(entry: entry, reading: r, metric: .weather)
                    Big(text: temperature(r), size: 40)
                    Text(title).font(.system(.footnote, design: .rounded).bold())
                }
                .padding(.top, 8).padding(.bottom, 10).padding(.horizontal, 12)
            case .systemMedium:
                Long(reading: r, isTomorrow: isTomorrow) {
                    Player(entry: entry, reading: r, metric: .weather)
                } words: {
                    Big(text: temperature(r), size: 46).layoutPriority(1)
                    Words(title: title, text: Metric.weather.quip(r))
                }
            default:
                Spacious(entry: entry, reading: r, title: title, isTomorrow: isTomorrow)
            }
        }
    }

    private var title: String { isTomorrow ? "Tomorrow" : "Now" }
    private func temperature(_ r: Reading) -> String { r.unit.text(isTomorrow ? r.day.high : r.hour.temperature) }

    /// Tomorrow is shown as it will be in the early afternoon.
    private var shown: WeatherEntry<SideIntent> {
        guard isTomorrow, let now = entry.reading else { return entry }
        let i = now.forecast.dayIndex(for: now.hour.date) + 1
        guard now.forecast.days.indices.contains(i) else { return entry }
        var later = entry
        later.reading = now.forecast.reading(at: now.forecast.days[i].start + 13 * 3600, unit: now.unit) ?? now
        return later
    }
}

// MARK: The long widget

/// The character on the left. On the right the answer, and below it the next hours.
struct Long<Figure: View, Answer: View>: View {
    var reading: Reading
    var isTomorrow = false
    var showsRain = false
    @ViewBuilder var figure: Figure
    @ViewBuilder var words: Answer

    var body: some View {
        GeometryReader { box in
            HStack(spacing: 12) {
                figure.frame(width: box.size.width * 0.385)
                VStack(spacing: 7) {
                    HStack(spacing: 9) { words }.frame(maxWidth: .infinity, alignment: .leading)
                    HoursRow(reading: reading, isTomorrow: isTomorrow, showsRain: showsRain)
                }
            }
            .frame(width: box.size.width, height: box.size.height)
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
    }
}

/// What the character says, beside the big number.
struct Words: View {
    var title: String?
    var text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let title { Text(title).font(.system(.caption, design: .rounded).weight(.semibold)).opacity(0.75).lineLimit(1) }
            Text(text).font(.system(.footnote, design: .rounded).bold()).lineLimit(2).minimumScaleFactor(0.75)
        }
    }
}

/// Four hours side by side: when, what it looks like or how likely rain is, and how warm.
struct HoursRow: View {
    @Environment(\.showsWidgetContainerBackground) private var hasBackground
    @Environment(\.widgetRenderingMode) private var mode
    var reading: Reading
    var isTomorrow = false
    var showsRain = false

    var body: some View {
        HStack(spacing: 0) {
            ForEach(hours, id: \.date) { hour in
                VStack(spacing: 2) {
                    Text(reading.clockLabel(hour.date)).font(.system(.caption, design: .rounded).weight(.medium)).opacity(0.78)
                    if showsRain {
                        Text(chance(hour)).font(.system(.footnote, design: .rounded).bold()).foregroundStyle(blue).frame(height: 24)
                    } else {
                        Image("Icon" + hour.condition.form(isDay: reading.isDaylight(hour)).assetName)
                            .resizable().widgetAccentedRenderingMode(.fullColor).scaledToFit().frame(width: 30, height: 24)
                    }
                    Text(reading.unit.text(hour.temperature)).font(.system(.subheadline, design: .rounded).bold())
                }
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spoken(hour))
            }
        }
    }

    private var hours: [HourWeather] { isTomorrow ? reading.throughTheDay : reading.nextFullHours(4) }
    private func chance(_ hour: HourWeather) -> String { "\(Int((hour.chance * 100).rounded()))%" }
    private func spoken(_ hour: HourWeather) -> String {
        let look = showsRain ? "rain " + chance(hour) : hour.condition.title(isDay: reading.isDaylight(hour))
        return [reading.clockLabel(hour.date), reading.unit.text(hour.temperature), look].joined(separator: ", ")
    }
    /// Readable on a bright sky and on a dark one.
    private var blue: Color { Color(Sky.rgb(hasBackground && mode == .fullColor && reading.sky.isBright ? 0x0B57C4 : 0xA9D2FF)) }
}

// MARK: The large widget

/// Character and temperature side by side, then what it feels like, four facts and the next twelve hours.
struct Spacious<Choice: PlacedIntent>: View {
    var entry: WeatherEntry<Choice>
    var reading: Reading
    var title = "Now"
    var isTomorrow = false

    var body: some View {
        let r = reading
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Player(entry: entry, reading: r, metric: .weather)
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).font(.system(.subheadline, design: .rounded).bold()).opacity(0.75)
                    Big(text: r.unit.text(isTomorrow ? r.day.high : r.hour.temperature), size: 76)
                    Text("High \(r.unit.text(r.day.high))  Low \(r.unit.text(r.day.low))")
                        .font(.system(.subheadline, design: .rounded).bold()).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                }
                .frame(width: 132, alignment: .leading)
            }
            .frame(maxHeight: .infinity)
            Text(Metric.weather.quip(r)).font(.system(.title3, design: .rounded).bold()).lineLimit(1).minimumScaleFactor(0.7)
            Text(isTomorrow ? r.day.condition.title(isDay: true) : Metric.weather.headline(r))
                .font(.system(.subheadline, design: .rounded).weight(.medium)).opacity(0.8).lineLimit(1).minimumScaleFactor(0.8)
            Facts(reading: r, isTomorrow: isTomorrow).padding(.top, 10)
            HourLine(reading: morning, count: 12).frame(height: 70).padding(.top, 10)
        }
        .padding(.horizontal, 18).padding(.vertical, 14)
    }

    /// Tomorrow's line begins at eight, today's begins now.
    private var morning: Reading {
        guard isTomorrow else { return reading }
        return reading.forecast.reading(at: reading.day.start + 8 * 3600, unit: reading.unit) ?? reading
    }
}

/// Four small facts in a row.
struct Facts: View {
    var reading: Reading
    var isTomorrow = false

    var body: some View {
        HStack(spacing: 0) {
            ForEach(list) { fact in
                VStack(spacing: 1) {
                    Text(fact.name).font(.system(.caption, design: .rounded).weight(.medium)).opacity(0.75)
                    Text(fact.value).font(.system(.subheadline, design: .rounded).bold()).monospacedDigit()
                }
                .lineLimit(1).minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.vertical, 8)
        .background(reading.sky.glass.opacity(0.7), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private struct Fact: Identifiable {
        var name: String, value: String
        var id: String { name }
        init(_ name: String, _ value: String) { self.name = name; self.value = value }
    }

    private var list: [Fact] {
        let r = reading, h = r.hour, d = r.day
        if isTomorrow {
            let hours = r.forecast.hours.filter { $0.date >= d.start && $0.date < d.start + 86_400 }
            return [Fact("Rain", percent(d.chance)), Fact("Wind", "\(Int((hours.map(\.windSpeed).max() ?? h.windSpeed).rounded())) km/h"),
                    Fact("UV", "\(Int(d.maxUV.rounded()))"), Fact("Sunrise", d.sunrise.map { r.time($0) } ?? "–")]
        }
        // The sun goes down next, or it comes up next.
        let set = d.sunset.flatMap { $0 > h.date ? $0 : nil }, rise = r.forecast.days.compactMap(\.sunrise).first { $0 > h.date }
        let isBeforeDawn = (d.sunrise ?? .distantPast) > h.date
        let sun = isBeforeDawn || set == nil ? Fact("Sunrise", rise.map { r.time($0) } ?? "–") : Fact("Sunset", set.map { r.time($0) } ?? "–")
        return [Fact("Feels like", r.unit.text(h.feelsLike)), Fact("Rain", percent(h.chance)), Fact("Wind", "\(Int(h.windSpeed.rounded())) km/h"), sun]
    }

    private func percent(_ share: Double) -> String { "\(Int((share * 100).rounded()))%" }
}

// MARK: Lock Screen

struct LockWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "lock", intent: WeatherIntent.self, provider: WeatherProvider<WeatherIntent>()) { LockView(entry: $0) }
            .configurationDisplayName("Weather")
            .description("The temperature and what comes next.")
            .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct LockView: View {
    @Environment(\.widgetFamily) private var family
    var entry: WeatherEntry<WeatherIntent>

    var body: some View {
        Group {
            if let r = entry.reading {
                switch family {
                case .accessoryInline:
                    Label("\(r.unit.text(r.hour.temperature)) \(Metric.weather.headline(r))", systemImage: Metric.weather.symbol(r))
                case .accessoryCircular:
                    Gauge(value: min(max(r.hour.temperature, r.day.low), r.day.high), in: r.day.low...max(r.day.high, r.day.low + 1)) {
                        Image(systemName: Metric.weather.symbol(r))
                    } currentValueLabel: {
                        Text(r.unit.text(r.hour.temperature)).fontDesign(.rounded).fontWeight(.semibold)
                    }
                    .gaugeStyle(.accessoryCircular)
                default:
                    HStack(spacing: 6) {
                        still(r.cast(.weather)).frame(width: 58, height: 58)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(r.unit.text(r.hour.temperature)).font(.system(size: 28, weight: .semibold, design: .rounded)).monospacedDigit()
                            Text(Metric.weather.headline(r)).font(.system(.caption, design: .rounded).weight(.semibold)).lineLimit(2).minimumScaleFactor(0.8)
                        }
                        Spacer(minLength: 0)
                    }
                }
            } else {
                Image(systemName: "cloud.fill")
            }
        }
        .widgetURL(entry.link(.weather))
        .containerBackground(for: .widget) { Color.clear }
    }
}

// MARK: Parts

/// A character that holds still, for lists and the Lock Screen.
private func still(_ cast: Cast) -> some View {
    Spotlight(cast: cast) { Picture(cast: cast, isIcon: true) }
}

/// Background, ink and the way into the app. Shared by all Home Screen widgets.
struct Page<Choice: PlacedIntent, Content: View>: View {
    @Environment(\.showsWidgetContainerBackground) private var hasBackground
    @Environment(\.widgetRenderingMode) private var mode
    var entry: WeatherEntry<Choice>
    var metric: Metric
    var light: UnitPoint
    @ViewBuilder var content: (Reading) -> Content

    var body: some View {
        let sky = entry.reading?.sky ?? Sky(top: Sky.rgb(0x74BDF8), bottom: Sky.rgb(0xE6F4FF), daylight: 1)
        Group {
            if let r = entry.reading {
                content(r)
            } else {
                VStack(spacing: 2) {
                    still(.cloud).frame(maxWidth: 130, maxHeight: 80)
                    Text(SharedStore.places.isEmpty ? "Open the app to choose a place" : "No connection").font(.system(.footnote, design: .rounded).bold()).multilineTextAlignment(.center)
                }
                .padding(12)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // On StandBy and with clear or tinted icons iOS takes the sky away, and white is the only ink that works.
        .foregroundStyle(hasBackground && mode == .fullColor ? sky.ink : .white)
        .widgetURL(entry.link(metric))
        .containerBackground(for: .widget) {
            Backdrop(sky: sky, cast: entry.reading?.cast(metric) ?? .cloud, light: light)
        }
    }
}

/// The character with its shadow. A tap makes it play.
struct Player<Choice: PlacedIntent>: View {
    var entry: WeatherEntry<Choice>
    var reading: Reading
    var metric: Metric
    var cast: Cast?

    var body: some View {
        let who = cast ?? reading.cast(metric)
        Button(intent: PokeIntent()) {
            LiveCharacter(cast: who, clock: entry.clock, isLive: entry.isLive, daylight: reading.sky.daylight,
                          phase: who == .moon ? Moon.phase(on: reading.hour.date) : nil,
                          pressure: who == .dial ? reading.hour.pressure : nil)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(metric.form(reading).title)
        .accessibilityHint("Plays a trick")
    }
}

struct Big: View {
    var text: String
    var size: CGFloat
    var body: some View {
        Text(text)
            .font(.system(size: size, weight: .semibold, design: .rounded))
            .tracking(-size * 0.025)
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .contentTransition(.numericText())
            .widgetAccentable()
    }
}

/// The temperature of the next hours as one line, with three numbers on it: now, the highest and the lowest.
struct HourLine: View {
    var reading: Reading
    var count: Int

    var body: some View {
        let hours = reading.ahead(count + 1), values = hours.map(\.temperature)
        GeometryReader { box in
            let low = values.min() ?? 0, high = max(values.max() ?? 1, low + 4), step = box.size.width / CGFloat(max(1, values.count - 1))
            let top: CGFloat = 16, base = box.size.height - 18
            let y = { (v: Double) -> CGFloat in base - CGFloat((v - low) / (high - low)) * (base - top) }
            ZStack(alignment: .topLeading) {
                Curve(values: values.map { (($0 - low) / (high - low)) })
                    .stroke(style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .frame(height: base - top).offset(y: top)
                Circle().frame(width: 11, height: 11).position(x: 0, y: y(values.first ?? low))
                ForEach([4, 8, 12], id: \.self) { i in
                    if hours.indices.contains(i) {
                        let x = min(CGFloat(i) * step, box.size.width - 12)
                        // The last number sits a little before the end, where the line may still be higher.
                        let here: Double = hours[i].temperature, before: Double = hours[i - 1].temperature
                        let height: Double = i == 12 ? max(here, (here + before) / 2) : here
                        Text(reading.unit.text(here)).font(.system(.caption2, design: .rounded).bold()).monospacedDigit().fixedSize()
                            .position(x: x, y: y(height) - 11)
                        Text(reading.clockLabel(hours[i].date)).font(.system(.caption2, design: .rounded).weight(.medium)).opacity(0.75).fixedSize()
                            .position(x: x, y: box.size.height - 6)
                    }
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Next \(count) hours: \(reading.unit.text(values.min() ?? 0)) to \(reading.unit.text(values.max() ?? 0))")
    }
}

/// A smooth line through values between 0 and 1. It never swings past them.
struct Curve: Shape {
    var values: [Double]

    func path(in rect: CGRect) -> Path {
        guard values.count > 1 else { return Path() }
        let steps = zip(values.dropFirst(), values).map { $0 - $1 }, dx = rect.width / CGFloat(values.count - 1)
        func slope(_ i: Int) -> Double {
            if i == 0 { return steps[0] }
            if i == values.count - 1 { return steps[i - 1] }
            let a = steps[i - 1], b = steps[i]
            return a * b > 0 ? 2 * a * b / (a + b) : 0
        }
        func point(_ i: Double, _ v: Double) -> CGPoint { CGPoint(x: rect.minX + CGFloat(i) * dx, y: rect.maxY - CGFloat(v) * rect.height) }
        var p = Path()
        p.move(to: point(0, values[0]))
        for i in 1..<values.count {
            let x = Double(i)
            p.addCurve(to: point(x, values[i]), control1: point(x - 2.0 / 3, values[i - 1] + slope(i - 1) / 3), control2: point(x - 1.0 / 3, values[i] - slope(i) / 3))
        }
        return p
    }
}
