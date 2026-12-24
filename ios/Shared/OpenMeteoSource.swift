import Foundation

/// Live weather for the test phase. It needs no key and no paid Apple account.
/// Its free tier is for non-commercial use, so WeatherKit replaces it before the App Store.
struct OpenMeteoSource: WeatherSource {
    enum Failure: Error { case badResponse, empty }

    func forecast(latitude: Double, longitude: Double) async throws -> Forecast {
        let data = try await Self.load(latitude, longitude)
        let forecast = try Self.decode(data, now: .now)
        WeatherCache.keep(data, latitude, longitude)
        return forecast
    }

    private static func load(_ latitude: Double, _ longitude: Double) async throws -> Data {
        let (data, response) = try await URLSession.shared.data(for: URLRequest(url: url(latitude, longitude), timeoutInterval: 12))
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw Failure.badResponse }
        return data
    }

    static func url(_ latitude: Double, _ longitude: Double) -> URL {
        var c = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        c.queryItems = [
            // Two decimals is about a kilometre: enough for a forecast, and kinder to privacy.
            .init(name: "latitude", value: String(format: "%.2f", latitude)),
            .init(name: "longitude", value: String(format: "%.2f", longitude)),
            .init(name: "hourly", value: "temperature_2m,apparent_temperature,dew_point_2m,relative_humidity_2m,precipitation,precipitation_probability,cloud_cover,visibility,pressure_msl,wind_speed_10m,wind_gusts_10m,wind_direction_10m,uv_index,weather_code"),
            // What it is like right now. The hours alone would only be a forecast.
            .init(name: "current", value: "temperature_2m,apparent_temperature,relative_humidity_2m,cloud_cover,pressure_msl,wind_speed_10m,wind_gusts_10m,wind_direction_10m,weather_code"),
            .init(name: "daily", value: "sunrise,sunset"),
            .init(name: "minutely_15", value: "precipitation"),
            .init(name: "timezone", value: "auto"),
            .init(name: "timeformat", value: "unixtime"),
            .init(name: "forecast_days", value: "11"),
        ]
        return c.url!
    }

    struct Reply: Decodable {
        struct Hourly: Decodable {
            var time: [Double]
            var temperature_2m, apparent_temperature, dew_point_2m, relative_humidity_2m: [Double?]
            var precipitation, precipitation_probability, cloud_cover, visibility: [Double?]
            var pressure_msl, wind_speed_10m, wind_gusts_10m, wind_direction_10m, uv_index, weather_code: [Double?]
        }
        struct Daily: Decodable { var time: [Double]; var sunrise, sunset: [Double?] }
        struct Quarter: Decodable { var time: [Double]; var precipitation: [Double?] }
        struct Current: Decodable {
            var time: Double
            var temperature_2m, apparent_temperature, relative_humidity_2m, cloud_cover, pressure_msl: Double?
            var wind_speed_10m, wind_gusts_10m, wind_direction_10m, weather_code: Double?
        }
        var timezone: String
        var current: Current?
        var hourly: Hourly
        var daily: Daily
        var minutely_15: Quarter?
    }

    static func decode(_ data: Data, now: Date) throws -> Forecast {
        let r = try JSONDecoder().decode(Reply.self, from: data)
        let h = r.hourly
        let zone = TimeZone(identifier: r.timezone) ?? .current

        // A missing number repeats the last known one, so that one gap doesn't break the curve.
        func filled(_ list: [Double?], _ start: Double) -> [Double] {
            var last = list.compactMap { $0 }.first ?? start
            return h.time.indices.map { i in
                if i < list.count, let v = list[i] { last = v }
                return last
            }
        }
        let temp = filled(h.temperature_2m, 0), feels = filled(h.apparent_temperature, 0), dew = filled(h.dew_point_2m, 0)
        let humidity = filled(h.relative_humidity_2m, 50), rain = filled(h.precipitation, 0), chance = filled(h.precipitation_probability, 0)
        let cloud = filled(h.cloud_cover, 0), sight = filled(h.visibility, 20_000), pressure = filled(h.pressure_msl, 1013)
        let wind = filled(h.wind_speed_10m, 0), gust = filled(h.wind_gusts_10m, 0), direction = filled(h.wind_direction_10m, 0)
        let uv = filled(h.uv_index, 0), code = filled(h.weather_code, 0)

        // Rain, its chance and its code tell of the hour that ends at their time. Here every hour tells of what begins with it.
        func isWet(_ i: Int) -> Bool { [.rain, .snow, .storm].contains(condition(code: Int(code[i]), wind: 0)) }
        var hours = h.time.indices.map { i in
            let next = min(i + 1, h.time.count - 1)
            return HourWeather(
                date: Date(timeIntervalSince1970: h.time[i]),
                temperature: temp[i], feelsLike: feels[i], dewPoint: dew[i], humidity: humidity[i] / 100,
                precipitation: rain[next], chance: chance[next] / 100, cloudCover: cloud[i] / 100,
                visibility: sight[i] / 1000, pressure: pressure[i],
                windSpeed: wind[i], windGust: max(gust[i], wind[i]), windDirection: direction[i], uvIndex: uv[i],
                condition: condition(code: Int(code[isWet(i) || isWet(next) ? next : i]), wind: wind[i]))
        }
        guard hours.count > 1 else { throw Failure.empty }
        if let current = r.current { adjust(&hours, to: current) }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let groups = Dictionary(grouping: hours) { calendar.startOfDay(for: $0.date) }
        // The service begins every day with the offset of the first one, an hour off after a clock change. Its noon is always on the right day.
        // The sunset is taken from the same row, because in the far north it can come after midnight.
        func sun(_ list: [Double?], on start: Date) -> Date? {
            guard let row = r.daily.time.firstIndex(where: { calendar.isDate(Date(timeIntervalSince1970: $0 + 43_200), inSameDayAs: start) }),
                  list.indices.contains(row), let time = list[row], time > 0 else { return nil }
            return Date(timeIntervalSince1970: time)
        }
        let days: [DayWeather] = groups.keys.sorted().prefix(10).map { start in
            let list = groups[start]!
            var rise = sun(r.daily.sunrise, on: start), set = sun(r.daily.sunset, on: start), staysUp: Bool?
            // Where the sun stays up, the service reports it from midnight to midnight. Where it stays down, both are the same midnight.
            if let from = rise, let to = set, !(1..<86_400).contains(to.timeIntervalSince(from)) {
                staysUp = to > from
                rise = nil
                set = nil
            }
            return DayWeather(
                start: start,
                low: list.map(\.temperature).min()!, high: list.map(\.temperature).max()!,
                condition: typical(list, calendar), chance: list.map(\.chance).max()!,
                precipitation: list.map(\.precipitation).reduce(0, +), maxUV: list.map(\.uvIndex).max()!,
                sunrise: rise, sunset: set, sunStaysUp: staysUp)
        }

        return Forecast(timeZone: zone, hours: hours, days: days,
                        nextHour: minutes(r.minutely_15, now: now), nextHourStart: now, fetched: now,
                        sourceName: "Open-Meteo.com", sourceURL: URL(string: "https://open-meteo.com/")!)
    }

    /// Moves the two hours around the present, so that the curve runs through what is measured now.
    private static func adjust(_ hours: inout [HourWeather], to c: Reply.Current) {
        let position = (c.time - hours[0].date.timeIntervalSince1970) / 3600, i = Int(position)
        guard position >= 0, i + 1 < hours.count else { return }
        let guess = hours[i].blended(with: hours[i + 1], position - Double(i))
        func shift(_ key: WritableKeyPath<HourWeather, Double>, to value: Double?, in range: ClosedRange<Double> = -200...2000) {
            guard let value else { return }
            let change = value - guess[keyPath: key]
            for k in [i, i + 1] { hours[k][keyPath: key] = min(range.upperBound, max(range.lowerBound, hours[k][keyPath: key] + change)) }
        }
        shift(\.temperature, to: c.temperature_2m)
        shift(\.feelsLike, to: c.apparent_temperature)
        shift(\.humidity, to: c.relative_humidity_2m.map { $0 / 100 }, in: 0...1)
        shift(\.cloudCover, to: c.cloud_cover.map { $0 / 100 }, in: 0...1)
        shift(\.pressure, to: c.pressure_msl)
        shift(\.windSpeed, to: c.wind_speed_10m, in: 0...400)
        shift(\.windGust, to: c.wind_gusts_10m, in: 0...500)
        for k in [i, i + 1] { hours[k].windGust = max(hours[k].windGust, hours[k].windSpeed) }
        if let way = c.wind_direction_10m { hours[i].windDirection = way }
        if let code = c.weather_code { hours[i].condition = condition(code: Int(code), wind: c.wind_speed_10m ?? hours[i].windSpeed) }
    }

    static func condition(code: Int, wind: Double) -> Condition {
        let base: Condition
        switch code {
        case 0, 1: base = .clear
        case 2: base = .partly
        case 3: base = .cloudy
        case 45, 48: return .fog
        case 71...77, 85, 86: return .snow
        case 95...99: return .storm
        case 51...67, 80...82: return .rain
        default: base = .cloudy
        }
        return wind >= 40 ? .wind : base
    }

    /// The daytime condition that matters most: wet hours count for more than dry ones.
    private static func typical(_ list: [HourWeather], _ calendar: Calendar) -> Condition {
        let daytime = list.filter { (7..<21).contains(calendar.component(.hour, from: $0.date)) }
        var score: [Condition: Double] = [:]
        for h in daytime.isEmpty ? list : daytime { score[h.condition, default: 0] += h.precipitation > 0.1 ? 2.5 : 1 }
        return score.max { ($0.value, $0.key.rawValue) < ($1.value, $1.key.rawValue) }?.key ?? .cloudy
    }

    /// Quarter-hour totals turned into a line with one value a minute. Empty if a quarter of the next hour is unknown.
    /// It is smooth while it rains, but begins and ends sharply: otherwise the rain would seem to start minutes too early.
    private static func minutes(_ q: Reply.Quarter?, now: Date) -> [Double] {
        guard let q, q.time.count > 1 else { return [] }
        let t0 = q.time[0]
        func rate(_ i: Int) -> Double? {
            guard q.precipitation.indices.contains(i), let v = q.precipitation[i] else { return nil }
            return v * 4 // mm in 15 minutes to mm per hour
        }
        var line: [Double] = []
        for m in 0..<60 {
            // Every quarter carries the time of its end, so the present belongs to the next one.
            let x = (now.timeIntervalSince1970 + Double(m) * 60 - t0) / 900
            let i = Int(x.rounded(.down)) + 1, fromMiddle = x - (Double(i) - 0.5)
            guard let here = rate(i) else { return [] }
            guard here > 0.1, let beside = rate(fromMiddle < 0 ? i - 1 : i + 1), beside > 0.1 else { line.append(here); continue }
            line.append(here + (beside - here) * abs(fromMiddle))
        }
        return line
    }
}
