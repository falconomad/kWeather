import Foundation

/// The weather in one word. Every source maps its own codes to these.
enum Condition: String, Codable, CaseIterable, Sendable {
    case clear, partly, cloudy, rain, storm, snow, wind, fog

    func title(isDay: Bool) -> String {
        switch self {
        case .clear: return isDay ? "Clear" : "Clear night"
        case .partly: return "Partly cloudy"
        case .cloudy: return "Cloudy"
        case .rain: return "Rain"
        case .storm: return "Thunderstorm"
        case .snow: return "Snow"
        case .wind: return "Windy"
        case .fog: return "Fog"
        }
    }

    func form(isDay: Bool) -> Form {
        switch self {
        case .clear: return isDay ? .sun : .moon
        case .partly: return isDay ? .sunCloud : .moonCloud
        case .cloudy: return .cloud
        case .rain: return .rain
        case .storm: return .storm
        case .snow: return .snowflake
        case .wind: return .pinwheel
        case .fog: return .fog
        }
    }

}

/// The shapes the object can take. The raw value is the scene number in Object.metal.
enum Form: Int, CaseIterable, Identifiable, Sendable {
    case sun, sunCloud, cloud, rain, storm, snowflake, pinwheel, fog, moon, moonCloud, drop, dial
    var id: Int { rawValue }

    /// Name of the small picture in the asset catalogue, after "Icon".
    var assetName: String { "\(self)".prefix(1).uppercased() + "\(self)".dropFirst() }

    var title: String {
        switch self {
        case .sun: return "Sun"
        case .sunCloud: return "Sun and cloud"
        case .cloud: return "Cloud"
        case .rain: return "Rain"
        case .storm: return "Storm"
        case .snowflake: return "Snow"
        case .pinwheel: return "Wind"
        case .fog: return "Fog"
        case .moon: return "Moon"
        case .moonCloud: return "Moon and cloud"
        case .drop: return "Humidity"
        case .dial: return "Pressure"
        }
    }
}

struct HourWeather: Sendable, Equatable {
    var date: Date
    var temperature: Double      // °C
    var feelsLike: Double        // °C
    var dewPoint: Double         // °C
    var humidity: Double         // 0...1
    var precipitation: Double    // mm per hour
    var chance: Double           // 0...1
    var cloudCover: Double       // 0...1
    var visibility: Double       // km
    var pressure: Double         // hPa
    var windSpeed: Double        // km/h
    var windGust: Double         // km/h
    var windDirection: Double    // degrees, where the wind comes from
    var uvIndex: Double
    var condition: Condition

    /// What falls, or would fall. The condition knows it best. Without rain or snow in it, the temperature decides.
    var fallsAsSnow: Bool {
        switch condition {
        case .snow: return true
        case .rain, .storm: return false
        default: return temperature <= 1
        }
    }

    /// Numbers glide between hours. The condition changes on the hour.
    func blended(with next: HourWeather, _ t: Double) -> HourWeather {
        func mix(_ key: KeyPath<HourWeather, Double>) -> Double {
            self[keyPath: key] + (next[keyPath: key] - self[keyPath: key]) * t
        }
        return HourWeather(
            date: date.addingTimeInterval(next.date.timeIntervalSince(date) * t),
            temperature: mix(\.temperature), feelsLike: mix(\.feelsLike), dewPoint: mix(\.dewPoint),
            humidity: mix(\.humidity), precipitation: mix(\.precipitation), chance: mix(\.chance),
            cloudCover: mix(\.cloudCover), visibility: mix(\.visibility), pressure: mix(\.pressure),
            windSpeed: mix(\.windSpeed), windGust: mix(\.windGust), windDirection: windDirection,
            uvIndex: mix(\.uvIndex), condition: condition)
    }
}

struct DayWeather: Sendable, Equatable, Identifiable {
    var start: Date
    var low: Double
    var high: Double
    var condition: Condition
    var chance: Double
    var precipitation: Double
    var maxUV: Double
    /// Missing in polar summer and winter.
    var sunrise: Date?
    var sunset: Date?
    /// Without a sunrise: true in polar summer, false in polar winter.
    var sunStaysUp: Bool?
    var id: Date { start }

    /// Whether a moment on this day is in daylight. If nothing is known about the sun, the caller's guess decides.
    func isDaylight(_ date: Date, fallback: Bool) -> Bool {
        guard let sunrise, let sunset else { return sunStaysUp ?? fallback }
        return date >= sunrise && date < sunset
    }
}

struct Forecast: Sendable {
    var timeZone: TimeZone
    var hours: [HourWeather]
    var days: [DayWeather]
    /// Rain or snow in mm per hour for the next 60 minutes, one value a minute. Empty if unknown.
    var nextHour: [Double]
    var nextHourStart = Date.now
    var fetched: Date
    var sourceName: String
    var sourceURL: URL

    func hour(at date: Date) -> HourWeather? {
        guard let first = hours.first, let last = hours.last else { return nil }
        if date <= first.date { return first }
        if date >= last.date { return last }
        // Hours are evenly spaced, so jump straight to the right one.
        let position = date.timeIntervalSince(first.date) / 3600
        let i = min(max(Int(position), 0), hours.count - 2)
        return hours[i].blended(with: hours[i + 1], position - Double(i))
    }

    func dayIndex(for date: Date) -> Int {
        max(0, days.lastIndex { $0.start <= date } ?? 0)
    }

    /// The last quarter hour of a day. On the night when the clocks go forward the day has only 23 hours.
    func lastQuarter(of day: DayWeather) -> Date {
        let end = day.start + 23.75 * 3600
        guard let next = days.first(where: { $0.start > day.start }) else { return end }
        return min(end, next.start - 900)
    }

    /// The rest of the next hour. The forecast may be a few minutes old, so what has already passed is left out.
    func comingMinutes(at now: Date) -> [Double] {
        Array(nextHour.dropFirst(max(0, Int(now.timeIntervalSince(nextHourStart) / 60))))
    }

    /// When rain or snow starts or stops within the next hour. Nothing if it stays dry or is unknown.
    func nextHourSummary(at now: Date) -> String? {
        let v = comingMinutes(at: now)
        guard let first = v.first, v.contains(where: { $0 > 0.1 }) else { return nil }
        // What falls is decided at the moment when it falls.
        let wait = v.firstIndex { $0 > 0.1 } ?? 0
        let word = hour(at: now + Double(wait) * 60)?.fallsAsSnow == true ? "Snow" : "Rain"
        func inMinutes(_ n: Int) -> String { "in about \(n) minute\(n == 1 ? "" : "s")" }
        if first > 0.1 {
            if let end = v.firstIndex(where: { $0 <= 0.1 }) { return "\(word) stops \(inMinutes(end))" }
            // Without a connection less than an hour may be known. After that it may well go on.
            return v.count < 45 ? "\(word) for at least \(v.count) minute\(v.count == 1 ? "" : "s")" : "\(word) for the next hour"
        }
        return "\(word) starts \(inMinutes(wait))"
    }

    /// When the current condition ends, if that is within the next 12 hours.
    func conditionEnds(after date: Date) -> Date? {
        guard let first = hours.first else { return nil }
        let i = Int(date.timeIntervalSince(first.date) / 3600)
        guard hours.indices.contains(i) else { return nil }
        let now = hours[i].condition
        return hours[i...].prefix(13).first { $0.condition != now }?.date
    }
}

struct Place: Codable, Hashable, Identifiable, Sendable {
    /// The name of a place that nobody could name, for example without a connection.
    static let unnamed = "Current location"

    var name: String
    var detail: String
    var latitude: Double
    var longitude: Double
    var isCurrent = false
    var id: String { isCurrent ? "current" : String(format: "%.2f,%.2f", latitude, longitude) }

    /// Within about 3 km. The weather is the same there.
    func isNear(_ other: Place) -> Bool { abs(latitude - other.latitude) + abs(longitude - other.longitude) <= 0.03 }

    /// Without a connection a place has no name. If the phone has hardly moved, the name it had is still right.
    func named(like old: Place?) -> Place {
        guard name == Place.unnamed, let old, isNear(old) else { return self }
        var place = self
        place.name = old.name
        place.detail = old.detail
        return place
    }
}

/// Anything that can deliver a forecast. WeatherKit will be a second type that conforms to this.
protocol WeatherSource: Sendable {
    func forecast(latitude: Double, longitude: Double) async throws -> Forecast
}
