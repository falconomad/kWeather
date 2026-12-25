import Foundation

/// Every widget answers one question. These are the answers in words.
extension Reading {
    /// When it gets wet or dry, in a word or two and a line below.
    var umbrella: (big: String, small: String, isWet: Bool, isSnow: Bool) {
        func word(_ isSnow: Bool) -> String { isSnow ? "Snow" : "Rain" }
        let isSnow = hour.fallsAsSnow
        // The next hour, minute by minute.
        let gone = max(0, Int(hour.date.timeIntervalSince(forecast.nextHourStart) / 60)), minutes = Array(forecast.nextHour.dropFirst(gone))
        let wet = (minutes.first ?? hour.precipitation) > 0.1
        // A widget may stay as it is for half an hour or longer. "12 min" would soon be wrong, a time of day stays right.
        // The forecast changes on the quarter hour, so a minute more or less is only rounding.
        func clock(_ minute: Int) -> String {
            let date = forecast.nextHourStart.timeIntervalSince1970 + Double(gone + minute) * 60
            return time(Date(timeIntervalSince1970: (date / 300).rounded() * 300))
        }
        if wet {
            if let end = minutes.firstIndex(where: { $0 <= 0.1 }) { return (clock(end), "\(word(isSnow)) stops", true, isSnow) }
            guard let end = forecast.hours.first(where: { $0.date > hour.date && $0.precipitation <= 0.1 }) else { return (word(isSnow), "All day", true, isSnow) }
            return (time(end.date), "\(word(isSnow)) stops", true, isSnow)
        }
        if let start = minutes.firstIndex(where: { $0 > 0.1 }), start > 0 {
            let willSnow = forecast.hour(at: hour.date + Double(start) * 60)?.fallsAsSnow ?? isSnow
            return (clock(start), "\(word(willSnow)) starts", true, willSnow)
        }
        let next = forecast.hours.first { $0.date > hour.date && $0.date < hour.date + 86_400 && $0.precipitation > 0.1 && $0.chance >= 0.3 }
        guard let next else { return ("Dry", "For 24 hours", false, false) }
        return (time(next.date), "\(word(next.fallsAsSnow)) starts", false, next.fallsAsSnow)
    }

    /// The hours from now on, for curves and bars.
    func ahead(_ count: Int) -> [HourWeather] {
        (0..<count).compactMap { forecast.hour(at: hour.date + Double($0) * 3600) }
    }

    /// The next hours on the hour. It is 16:29, so the first is 17:00.
    func nextFullHours(_ count: Int) -> [HourWeather] { Array(forecast.hours.lazy.filter { $0.date > hour.date }.prefix(count)) }

    /// How the shown day goes: morning, noon, afternoon and evening.
    var throughTheDay: [HourWeather] { [9, 12, 15, 18].compactMap { forecast.hour(at: day.start + $0 * 3600) } }

    func isDaylight(_ hour: HourWeather) -> Bool {
        let i = forecast.dayIndex(for: hour.date)
        return forecast.days.indices.contains(i) ? forecast.days[i].isDaylight(hour.date, fallback: hour.uvIndex > 0) : isDay
    }

    func clockLabel(_ date: Date) -> String {
        var style = Date.FormatStyle().hour()
        style.timeZone = forecast.timeZone
        return date.formatted(style)
    }

    func dayName(_ day: DayWeather) -> String {
        if day.start == self.day.start { return "Today" }
        var style = Date.FormatStyle().weekday(.abbreviated)
        style.timeZone = forecast.timeZone
        return day.start.formatted(style)
    }
}

extension Metric {
    /// For the Lock Screen, where iOS draws in one colour.
    func symbol(_ r: Reading) -> String {
        switch r.hour.condition {
        case .clear: return r.isDay ? "sun.max.fill" : "moon.fill"
        case .partly: return r.isDay ? "cloud.sun.fill" : "cloud.moon.fill"
        case .cloudy: return "cloud.fill"
        case .rain: return "cloud.rain.fill"
        case .storm: return "cloud.bolt.rain.fill"
        case .snow: return "snowflake"
        case .wind: return "wind"
        case .fog: return "cloud.fog.fill"
        }
    }
}
