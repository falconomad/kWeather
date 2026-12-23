import Foundation
@testable import ForecastLogic

/// A reply in the exact shape Open-Meteo sends, with calm, dry weather. Each test changes only what it is about.
struct SampleReply {
    var timezone: String
    var hourly: [String: [Double?]]
    var hours: [Double]
    var current: [String: Double?]?
    var days: [Double]
    var sunrise: [Double?]
    var sunset: [Double?]
    var quarters: [Double]
    var rain: [Double?]
    var hasQuarters = true

    /// Like the service: hours and quarters begin at local midnight of the first day and run on evenly.
    init(_ timezone: String, from first: Date, days count: Int = 11) {
        self.timezone = timezone
        let t0 = first.timeIntervalSince1970
        hours = (0..<count * 24).map { t0 + Double($0) * 3600 }
        let calm: [String: Double] = [
            "temperature_2m": 10, "apparent_temperature": 9, "dew_point_2m": 5, "relative_humidity_2m": 70,
            "precipitation": 0, "precipitation_probability": 5, "cloud_cover": 20, "visibility": 24_000,
            "pressure_msl": 1015, "wind_speed_10m": 10, "wind_gusts_10m": 20, "wind_direction_10m": 240,
            "uv_index": 0, "weather_code": 0,
        ]
        let n = count * 24
        hourly = calm.mapValues { Array(repeating: $0, count: n) }
        days = (0..<count).map { t0 + Double($0) * 86_400 }
        sunrise = days.map { $0 + 7 * 3600 }
        sunset = days.map { $0 + 18 * 3600 }
        quarters = (0..<count * 96).map { t0 + Double($0) * 900 }
        rain = Array(repeating: 0, count: count * 96)
    }

    /// Rain falls evenly from one moment to another, both on a quarter hour. The service names every quarter after its end.
    mutating func rains(from start: Date, to end: Date, mmPerHour: Double) {
        for i in quarters.indices where quarters[i] - 900 >= start.timeIntervalSince1970 && quarters[i] <= end.timeIntervalSince1970 {
            rain[i] = mmPerHour / 4
        }
    }

    func json() throws -> Data {
        func list(_ values: [Double?]) -> [Any] { values.map { $0.map { $0 as Any } ?? NSNull() } }
        var hourlyPart: [String: Any] = hourly.mapValues(list)
        hourlyPart["time"] = hours
        var reply: [String: Any] = [
            "timezone": timezone, "hourly": hourlyPart,
            "daily": ["time": days, "sunrise": list(sunrise), "sunset": list(sunset)] as [String: Any],
        ]
        if hasQuarters { reply["minutely_15"] = ["time": quarters, "precipitation": list(rain)] as [String: Any] }
        if let current { reply["current"] = current.mapValues { $0.map { $0 as Any } ?? NSNull() } }
        return try JSONSerialization.data(withJSONObject: reply)
    }

    func forecast(at now: Date) throws -> Forecast { try OpenMeteoSource.decode(json(), now: now) }
}

/// "2026-06-16 14:05" on the clock of a place.
func moment(_ text: String, _ zone: String = "UTC") -> Date {
    let format = DateFormatter()
    format.locale = Locale(identifier: "en_US_POSIX")
    format.calendar = Calendar(identifier: .gregorian)
    format.timeZone = TimeZone(identifier: zone)!
    format.dateFormat = "yyyy-MM-dd HH:mm"
    return format.date(from: text)!
}
