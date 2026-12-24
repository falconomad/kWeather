import AppIntents
import SwiftUI
import WidgetKit

// MARK: What you can choose

struct PlaceEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Place"
    static let defaultQuery = PlaceQuery()
    var id: String
    var name: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }

    init(_ place: Place) {
        id = place.id
        name = place.isCurrent ? "My location" : place.name
    }
}

struct PlaceQuery: EntityQuery {
    func entities(for ids: [String]) async throws -> [PlaceEntity] {
        SharedStore.places.filter { ids.contains($0.id) }.map(PlaceEntity.init)
    }
    func suggestedEntities() async throws -> [PlaceEntity] { SharedStore.places.map(PlaceEntity.init) }
}

enum Measure: String, AppEnum {
    case wind, uv, humidity, visibility, pressure, sunMoon
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Measure"
    static let caseDisplayRepresentations: [Measure: DisplayRepresentation] = [.wind: "Wind", .uv: "UV", .humidity: "Humidity", .visibility: "Visibility", .pressure: "Pressure", .sunMoon: "Sun and moon"]
    var metric: Metric { Metric(rawValue: rawValue) ?? .wind }
}

enum Side: String, AppEnum {
    case left, right
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Day"
    static let caseDisplayRepresentations: [Side: DisplayRepresentation] = [.left: "Now", .right: "Tomorrow"]
}

protocol PlacedIntent: WidgetConfigurationIntent {
    var place: PlaceEntity? { get }
    var isLive: Bool { get }
}

struct WeatherIntent: PlacedIntent {
    static let title: LocalizedStringResource = "Weather"
    @Parameter(title: "Place") var place: PlaceEntity?
    @Parameter(title: "Animate", default: true) var isLive: Bool
}

struct MeasureIntent: PlacedIntent {
    static let title: LocalizedStringResource = "Measure"
    @Parameter(title: "Show", default: .wind) var measure: Measure
    @Parameter(title: "Place") var place: PlaceEntity?
    @Parameter(title: "Animate", default: true) var isLive: Bool
}

struct SideIntent: PlacedIntent {
    static let title: LocalizedStringResource = "Now and tomorrow"
    @Parameter(title: "Show", default: .left) var side: Side
    @Parameter(title: "Place") var place: PlaceEntity?
    @Parameter(title: "Animate", default: true) var isLive: Bool
}

/// A tap on the character: it does its trick right away. The app stays closed.
struct PokeIntent: AppIntent {
    static let title: LocalizedStringResource = "Tickle the weather"
    static let isDiscoverable: Bool = false
    func perform() async throws -> some IntentResult {
        UserDefaults.standard.set(Date.now.timeIntervalSince1970, forKey: "poked")
        UserDefaults.standard.set(UserDefaults.standard.integer(forKey: "pokes") + 1, forKey: "pokes")
        return .result()
    }
}

// MARK: Data

struct WeatherEntry<Choice: PlacedIntent>: TimelineEntry {
    var date: Date
    var choice: Choice
    var placeID: String
    var reading: Reading?
    /// Start of the twenty second round. The same for every widget, so neighbours move in time.
    var clock: Date
    var isLive: Bool
    /// Every change is a wobble of the character.
    var turned: Bool

    func link(_ metric: Metric?) -> URL? { WidgetLink(place: placeID, metric: metric).url }
}

struct WeatherProvider<Choice: PlacedIntent>: AppIntentTimelineProvider {
    /// An example for the gallery, before the app has been opened.
    func placeholder(in context: Context) -> WeatherEntry<Choice> { entry(Forecast.example(), Choice(), "current", .now, isStill: true) }

    func snapshot(for choice: Choice, in context: Context) async -> WeatherEntry<Choice> {
        let found = await forecast(choice)
        return entry(found?.1 ?? (context.isPreview ? Forecast.example() : nil), choice, found?.0 ?? "current", .now, isStill: context.isPreview)
    }

    func timeline(for choice: Choice, in context: Context) async -> Timeline<WeatherEntry<Choice>> {
        guard let (id, weather) = await forecast(choice) else {
            return Timeline(entries: [entry(nil, choice, "current", .now)], policy: .after(.now + 900))
        }
        // A new entry every five minutes, on the full ones, as Apple advises. The last ones are only seen when iOS takes much
        // longer than asked to come back: then the widget still goes on to the right hour, with a character that holds still.
        let now = Date.now, first = (now.timeIntervalSince1970 / Self.step).rounded(.down) * Self.step
        let next = (1...Int(pause / Self.step)).map { entry(weather, choice, id, Date(timeIntervalSince1970: first + Double($0) * Self.step)) }
        let late = [40.0 * 60, 100 * 60].map { entry(weather, choice, id, now + pause + $0, isStill: true) }
        return Timeline(entries: [entry(weather, choice, id, now)] + next + late, policy: .after(now + pause))
    }

    private static var step: TimeInterval { 300 }

    /// Half an hour by day. At night, while most phones lie still, an hour is enough.
    private var pause: TimeInterval { Calendar.current.component(.hour, from: .now) < 6 ? 3600 : 1800 }

    private func entry(_ weather: Forecast?, _ choice: Choice, _ id: String, _ date: Date, isStill: Bool = false) -> WeatherEntry<Choice> {
        // Rounds begin at full twenty seconds everywhere. After a tap the next round begins at once, so that no blink comes in between.
        var clock = Date(timeIntervalSince1970: (date.timeIntervalSince1970 / 20).rounded(.down) * 20 - 600)
        let poked = UserDefaults.standard.double(forKey: "poked"), pokes = UserDefaults.standard.integer(forKey: "pokes")
        if abs(date.timeIntervalSince1970 - poked) < 4 { clock = date - 600 }
        let isLive = !isStill && choice.isLive && !ProcessInfo.processInfo.isLowPowerModeEnabled
        // It changes with every tap and at every full five minutes, but not when the same weather is only loaded again.
        let turned = (Int(date.timeIntervalSince1970 / Self.step) + pokes) % 2 == 1
        return WeatherEntry(date: date, choice: choice, placeID: id, reading: weather?.reading(at: date, unit: SharedStore.unit),
                            clock: clock, isLive: isLive, turned: turned)
    }

    /// Fresh weather if there is any, otherwise the last known.
    private func forecast(_ choice: Choice) async -> (String, Forecast)? {
        let places = SharedStore.places
        guard let place = places.first(where: { $0.id == choice.place?.id }) ?? places.first else { return nil }
        if let fresh = await Desk.shared.weather(for: place) { return (place.id, fresh) }
        // Up to a day old is better than nothing.
        return WeatherCache.stored(place.latitude, place.longitude, younger: 86_400).map { (place.id, $0) }
    }
}

/// All widgets ask here. When several wake up together only one of them uses the radio, and the others wait for its answer.
private actor Desk {
    static let shared = Desk()
    private var asked: [String: Task<Forecast?, Never>] = [:]

    func weather(for place: Place) async -> Forecast? {
        if let running = asked[place.id] { return await running.value }
        // The app or another widget may have asked just now.
        if let known = WeatherCache.stored(place.latitude, place.longitude, younger: 1500) { return known }
        let task = Task<Forecast?, Never> { try? await OpenMeteoSource().forecast(latitude: place.latitude, longitude: place.longitude) }
        asked[place.id] = task
        let answer = await task.value
        asked[place.id] = nil
        return answer
    }
}

extension Forecast {
    /// A pleasant day, for the widget gallery.
    static func example(_ now: Date = .now) -> Forecast {
        let start = Calendar.current.startOfDay(for: now)
        let hours = (0..<72).map { i -> HourWeather in
            let h = Double(i % 24), warm = 17 + 7 * sin((h - 9) / 24 * 2 * .pi)
            return HourWeather(date: start + Double(i) * 3600, temperature: warm, feelsLike: warm, dewPoint: 10, humidity: 0.58, precipitation: h == 19 ? 1.2 : 0,
                               chance: h == 19 ? 0.7 : 0.05, cloudCover: 0.3, visibility: 24, pressure: 1019, windSpeed: 14, windGust: 26, windDirection: 240,
                               uvIndex: max(0, 6 * sin((h - 6) / 12 * .pi)), condition: h == 19 ? .rain : h > 13 ? .partly : .clear)
        }
        let days = (0..<3).map { d -> DayWeather in
            let day = start + Double(d) * 86_400
            return DayWeather(start: day, low: 10, high: 24, condition: .partly, chance: 0.4, precipitation: 1, maxUV: 6, sunrise: day + 6 * 3600, sunset: day + 20 * 3600)
        }
        return Forecast(timeZone: .current, hours: hours, days: days, nextHour: [], fetched: now, sourceName: "", sourceURL: URL(string: "https://open-meteo.com/")!)
    }
}
