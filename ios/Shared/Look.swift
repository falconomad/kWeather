import SwiftUI

// Colours and small answers that the app and its widgets share.

extension Color {
    init(_ c: SIMD3<Float>) { self.init(.sRGB, red: Double(c.x), green: Double(c.y), blue: Double(c.z)) }
}

extension Sky {
    var ink: Color { isBright ? Color(Sky.rgb(0x0B1D33)) : .white }
    var glass: Color { Color.white.opacity(isBright ? 0.55 : 0.15) }
    var line: Color { ink.opacity(0.14) }
}

extension Reading {
    var sky: Sky { Sky.at(hour, day: day, isDay: isDay) }
    /// From here on the sun is angry.
    var isHot: Bool { isDay && (hour.temperature >= 32 || hour.uvIndex >= 8) }
}

extension Forecast {
    func reading(at date: Date, unit: TemperatureUnit) -> Reading? {
        guard let hour = hour(at: date), !days.isEmpty else { return nil }
        let day = days[dayIndex(for: date)]
        return Reading(hour: hour, day: day, isDay: day.isDaylight(date, fallback: hour.uvIndex > 0), forecast: self, unit: unit)
    }
}
