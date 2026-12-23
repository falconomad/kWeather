import Foundation

enum Moon {
    static let cycle = 29.530588

    /// 0 is new moon, 0.5 is full moon.
    static func phase(on date: Date) -> Double {
        let knownNewMoon = 947_182_440.0 // 6 January 2000, 18:14 UTC
        let age = ((date.timeIntervalSince1970 - knownNewMoon) / 86_400).truncatingRemainder(dividingBy: cycle)
        return (age < 0 ? age + cycle : age) / cycle
    }

    static func illumination(_ phase: Double) -> Double { (1 - cos(phase * 2 * .pi)) / 2 }

    static func name(_ phase: Double) -> String {
        let names = ["New moon", "Waxing crescent", "First quarter", "Waxing gibbous",
                     "Full moon", "Waning gibbous", "Last quarter", "Waning crescent"]
        return names[Int((phase * 8).rounded()) % 8]
    }
}
