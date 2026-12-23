import Foundation

enum TemperatureUnit: String, Codable, Sendable {
    case celsius, fahrenheit
    func text(_ celsius: Double) -> String {
        let v = Int((self == .celsius ? celsius : celsius * 1.8 + 32).rounded())
        return (v < 0 ? "−" : "") + "\(abs(v))°"
    }
}

/// One moment at one place: everything the main screen needs.
struct Reading {
    var hour: HourWeather
    var day: DayWeather
    var isDay: Bool
    var forecast: Forecast
    var unit: TemperatureUnit

    func time(_ date: Date) -> String {
        var style = Date.FormatStyle(date: .omitted, time: .shortened)
        style.timeZone = forecast.timeZone
        return date.formatted(style)
    }

    /// Sunrise and sunset of the shown day. Once the sun is down, those of the next day.
    var sunTimes: (rise: Date?, set: Date?) {
        var shown = day
        if let set = day.sunset, set <= hour.date, let next = forecast.days.first(where: { $0.start > day.start }) { shown = next }
        return (shown.sunrise, shown.sunset)
    }
}

/// Each measure changes the object, the big number, the text and the curve.
enum Metric: String, CaseIterable, Identifiable, Sendable {
    case weather, rain, wind, uv, humidity, visibility, pressure, sunMoon
    var id: String { rawValue }

    var title: String {
        switch self {
        case .weather: return "Weather"
        case .rain: return "Rain"
        case .wind: return "Wind"
        case .uv: return "UV"
        case .humidity: return "Humidity"
        case .visibility: return "Visibility"
        case .pressure: return "Pressure"
        case .sunMoon: return "Sun and moon"
        }
    }

    /// For narrow tabs.
    var shortTitle: String { self == .sunMoon ? "Sun" : title }

    var unit: String? {
        switch self {
        case .rain: return "mm/h"
        case .wind: return "km/h"
        case .visibility: return "km"
        case .pressure: return "hPa"
        default: return nil
        }
    }

    func form(_ r: Reading) -> Form {
        switch self {
        case .weather: return r.hour.condition.form(isDay: r.isDay)
        case .rain: return r.hour.condition == .snow ? .snowflake : .rain
        case .wind: return .pinwheel
        case .uv: return .sun
        case .humidity: return .drop
        case .visibility: return .fog
        case .pressure: return .dial
        case .sunMoon: return .moon
        }
    }

    func value(_ r: Reading) -> String {
        let h = r.hour
        switch self {
        case .weather: return r.unit.text(h.temperature)
        case .rain: return h.precipitation < 0.05 ? "0" : String(format: "%.1f", h.precipitation)
        case .wind: return "\(Int(h.windSpeed.rounded()))"
        case .uv: return "\(Int(h.uvIndex.rounded()))"
        case .humidity: return "\(Int((h.humidity * 100).rounded()))%"
        case .visibility: return h.visibility < 10 ? String(format: "%.1f", h.visibility) : "\(Int(h.visibility.rounded()))"
        case .pressure: return "\(Int(h.pressure.rounded()))"
        case .sunMoon: return nextSunEvent(r).map { r.time($0.date) } ?? "–"
        }
    }

    func headline(_ r: Reading) -> String {
        let h = r.hour
        switch self {
        case .weather:
            let name = h.condition.title(isDay: r.isDay)
            guard let end = r.forecast.conditionEnds(after: h.date) else { return name }
            return "\(name) until \(r.time(end))"
        case .rain:
            if h.precipitation < 0.05 { return "Dry" }
            if h.condition == .snow { return "Snow" }
            return h.precipitation > 5 ? "Heavy rain" : "Rain"
        case .wind:
            let names = ["north", "north-east", "east", "south-east", "south", "south-west", "west", "north-west"]
            return "From the \(names[Int((h.windDirection / 45).rounded()) % 8])"
        case .uv:
            switch h.uvIndex.rounded() {
            case ..<3: return "Low"
            case ..<6: return "Moderate"
            case ..<8: return "High"
            case ..<11: return "Very high"
            default: return "Extreme"
            }
        case .humidity: return h.humidity > 0.8 ? "Damp air" : h.humidity < 0.4 ? "Dry air" : "Comfortable"
        case .visibility: return h.visibility < 1 ? "Very poor" : h.visibility < 5 ? "Poor" : h.visibility < 12 ? "Good" : "Very clear"
        case .pressure:
            guard let later = r.forecast.hour(at: h.date.addingTimeInterval(3 * 3600)) else { return "Steady" }
            let change = later.pressure - h.pressure
            return change > 0.8 ? "Rising" : change < -0.8 ? "Falling" : "Steady"
        case .sunMoon: return nextSunEvent(r)?.name ?? "No sunrise or sunset"
        }
    }

    func detail(_ r: Reading) -> String {
        let h = r.hour, d = r.day
        switch self {
        case .weather: return "Feels like \(r.unit.text(h.feelsLike)). High \(r.unit.text(d.high)), low \(r.unit.text(d.low))"
        case .rain: return "\(Int((h.chance * 100).rounded()))% chance. \(Int(d.precipitation.rounded())) mm over the day"
        case .wind: return "Gusts up to \(Int(h.windGust.rounded())) km/h"
        case .uv: return d.maxUV < 2.5 ? "Low all day" : "Peaks at \(Int(d.maxUV.rounded())) today"
        case .humidity: return "Dew point \(r.unit.text(h.dewPoint))"
        case .visibility: return "Cloud cover \(Int((h.cloudCover * 100).rounded()))%"
        case .pressure: return h.pressure > 1013 ? "High pressure, usually settled" : "Low pressure, usually changeable"
        case .sunMoon:
            let phase = Moon.phase(on: h.date)
            return "\(Moon.name(phase)), \(Int((Moon.illumination(phase) * 100).rounded()))% lit"
        }
    }

    private func nextSunEvent(_ r: Reading) -> (name: String, date: Date)? {
        let now = r.hour.date
        for day in r.forecast.days where day.start >= r.day.start {
            if let rise = day.sunrise, rise > now { return ("Sunrise", rise) }
            if let set = day.sunset, set > now { return ("Sunset", set) }
        }
        return nil
    }

    /// Height of the curve at a moment.
    func level(_ h: HourWeather, day: DayWeather) -> Double {
        switch self {
        case .weather: return h.temperature
        case .rain: return h.precipitation
        case .wind: return h.windSpeed
        case .uv: return h.uvIndex
        case .humidity: return h.humidity
        case .visibility: return min(h.visibility, 30)
        case .pressure: return h.pressure
        case .sunMoon:
            // A simple arc: zero at sunrise and sunset, one at midday.
            guard let rise = day.sunrise, let set = day.sunset else { return 0 }
            let noon = rise.addingTimeInterval(set.timeIntervalSince(rise) / 2)
            let half = cos(.pi * set.timeIntervalSince(rise) / 86_400)
            let v = cos(2 * .pi * h.date.timeIntervalSince(noon) / 86_400)
            return (v - half) / max(0.05, 1 - half)
        }
    }

    /// Bottom and top of the curve, padded so that a flat day looks flat.
    func range(_ values: [Double]) -> ClosedRange<Double> {
        var low = values.min() ?? 0, high = values.max() ?? 1
        let least: Double
        switch self {
        case .humidity: return 0...1
        case .visibility: return 0...30
        case .rain: low = 0; least = 4
        case .wind: low = 0; least = 30
        case .uv: low = 0; least = 4
        case .pressure: least = 14
        case .sunMoon: least = 1
        case .weather: least = 5
        }
        if high - low < least {
            if low == 0 && self != .weather { high = least } else {
                let middle = (high + low) / 2
                low = middle - least / 2; high = middle + least / 2
            }
        }
        return low...high
    }
}
