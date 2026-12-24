#if MEASURE
import QuartzCore
import SwiftUI

/// Measures how smoothly the app draws. It is only part of the app when it is built with the condition MEASURE,
/// see tools/measure.sh. The normal app doesn't contain a line of it.
///
///     -scene rain     the weather: sunny, partly, rain, snow, storm, wind, fog, sunrise, sunset or mixed
///     -script tabs    what happens: idle, tabs, play, scrub, places, updates or rest
///     -seconds 20     for how long. The first two seconds don't count
///
/// At the end it prints one line of JSON that begins with MEASURED, and the app closes.
@MainActor
enum Measure {
    private static let options = UserDefaults.standard
    private static let scene = options.string(forKey: "scene") ?? "mixed"
    private static let script = options.string(forKey: "script") ?? "idle"
    private static let length = max(5, options.double(forKey: "seconds"))
    private static let home = Place(name: "Here", detail: "", latitude: 1, longitude: 1), away = Place(name: "There", detail: "", latitude: 2, longitude: 2)

    static let source: any WeatherSource = Sample(scene: scene)

    // What has been counted
    private static var isCounting = false, began = 0.0, cpuAtStart = 0.0, memoryAtStart = 0.0
    private static var work: [String: [Double]] = [:], chip: [String: [Double]] = [:], shown: [String: [Double]] = [:]
    private static var turns: [Double] = [], rates = 0
    private static var beat: Beat?

    /// Main thread time of one round of drawing.
    static func drew(_ who: String, since start: Double) { if isCounting { work[who, default: []].append(CACurrentMediaTime() - start) } }
    /// Time on the graphics chip, and when the picture was handed over.
    static func finished(_ who: String, chip seconds: Double, at time: Double) {
        guard isCounting else { return }
        chip[who, default: []].append(seconds)
        shown[who, default: []].append(time)
    }
    static func changedRate() { if isCounting { rates += 1 } }

    static func run(_ model: AppModel) {
        guard beat == nil else { return }
        model.toggleSaved(home)
        model.toggleSaved(away)
        model.open(home)
        beat = Beat { turns.append($0) }
        Task {
            try? await Task.sleep(for: .seconds(2))
            began = CACurrentMediaTime()
            cpuAtStart = processorTime()
            memoryAtStart = memory()
            isCounting = true
            await act(model, until: began + length)
            isCounting = false
            report()
            model.toggleSaved(home)
            model.toggleSaved(away)
            exit(0)
        }
    }

    private static func act(_ model: AppModel, until end: Double) async {
        var i = 0
        while CACurrentMediaTime() < end {
            switch script {
            case "tabs": model.metric = Metric.allCases[i % Metric.allCases.count]
            case "play": if !model.isPlaying { model.scrub(to: 0); model.togglePlay() }
            case "scrub": model.scrub(to: Double(i % 96) / 4)
            case "places": model.open(i % 2 == 0 ? away : home)
            case "updates": model.forget(home); model.refresh()
            default: break
            }
            i += 1
            try? await Task.sleep(for: .seconds(script == "tabs" ? 0.6 : script == "scrub" ? 0.05 : script == "places" ? 1.2 : 0.5))
        }
        model.stop()
    }

    private static func report() {
        func spread(_ list: [Double]) -> [String: Double] {
            let s = list.sorted()
            guard !s.isEmpty else { return ["count": 0] }
            func at(_ share: Double) -> Double { (s[min(s.count - 1, Int(Double(s.count) * share))] * 1_000_000).rounded() / 1000 }
            return ["count": Double(s.count), "mean": (s.reduce(0, +) / Double(s.count) * 1_000_000).rounded() / 1000, "p50": at(0.5), "p95": at(0.95), "p99": at(0.99), "max": at(1)]
        }
        let passed = CACurrentMediaTime() - began
        var all: [String: Any] = ["scene": scene, "script": script, "seconds": passed, "cpuPercent": (processorTime() - cpuAtStart) / passed * 100,
                                  "memoryMB": memory(), "memoryGrowthMB": memory() - memoryAtStart, "rateChanges": rates,
                                  "mainThreadTurn": spread(turns), "missedTurns": turns.filter { $0 > 0.025 }.count]
        for (who, list) in work { all["cpu " + who] = spread(list) }
        for (who, list) in chip { all["gpu " + who] = spread(list); all["gpuBusyPercent " + who] = list.reduce(0, +) / passed * 100 }
        for (who, list) in shown { all["gap " + who] = spread(zip(list.dropFirst(), list).map { $0 - $1 }) }
        if let data = try? JSONSerialization.data(withJSONObject: all, options: .sortedKeys), let text = String(data: data, encoding: .utf8) { print("MEASURED " + text) }
        fflush(stdout)
    }

    private static func processorTime() -> Double {
        var use = rusage()
        getrusage(RUSAGE_SELF, &use)
        return Double(use.ru_utime.tv_sec + use.ru_stime.tv_sec) + Double(use.ru_utime.tv_usec + use.ru_stime.tv_usec) / 1e6
    }

    private static func memory() -> Double {
        var info = task_vm_info_data_t(), count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { p in
            p.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
        }
        return result == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : 0
    }

    /// Notices when the main thread misses a turn of the screen.
    @MainActor private final class Beat: NSObject {
        private var link: CADisplayLink?, last: Double?
        private let tell: (Double) -> Void
        init(_ tell: @escaping (Double) -> Void) {
            self.tell = tell
            super.init()
            let link = CADisplayLink(target: self, selector: #selector(tick))
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 60, preferred: 60)
            link.add(to: .main, forMode: .common)
            self.link = link
        }
        @objc private func tick() {
            let now = CACurrentMediaTime()
            if let last, Measure.isCounting { tell(now - last) }
            last = now
        }
    }
}

/// Weather that is the same at every run.
private struct Sample: WeatherSource {
    var scene: String

    func forecast(latitude: Double, longitude: Double) async throws -> Forecast {
        let now = Date.now, start = Calendar.current.startOfDay(for: now)
        let everything: [Condition] = [.clear, .partly, .cloudy, .rain, .storm, .snow, .wind, .fog]
        let hours = (0..<264).map { i -> HourWeather in
            let c: Condition
            switch scene {
            case "sunny", "sunrise", "sunset": c = .clear
            case "mixed": c = everything[(i / 3 + Int(latitude)) % everything.count]
            default: c = Condition(rawValue: scene) ?? .partly
            }
            let wet: Double = c == .rain ? 5 : c == .storm ? 4 : c == .snow ? 1.2 : 0, h = Double(i % 24)
            return HourWeather(date: start + Double(i) * 3600, temperature: c == .snow ? -2 : 17 + 7 * sin((h - 9) / 24 * 2 * .pi), feelsLike: 16, dewPoint: 9, humidity: 0.6,
                               precipitation: wet, chance: wet > 0 ? 0.9 : 0.1, cloudCover: c == .clear ? 0.05 : 0.6, visibility: c == .fog ? 1 : 24, pressure: 1016,
                               windSpeed: c == .wind ? 55 : 14, windGust: 60, windDirection: 240, uvIndex: 4, condition: c)
        }
        // By day at every hour of the clock, so that a run at night shows the same.
        let rise = scene == "sunrise" ? now - 600 : scene == "sunset" ? now - 9 * 3600 : scene == "mixed" ? start + 6 * 3600 : now - 5 * 3600
        let set = scene == "sunrise" ? now + 9 * 3600 : scene == "sunset" ? now + 600 : scene == "mixed" ? start + 20 * 3600 : now + 5 * 3600
        let days = (0..<10).map { d -> DayWeather in
            let shift = Double(d) * 86_400
            return DayWeather(start: start + shift, low: 10, high: 24, condition: hours[d * 24 + 13].condition, chance: 0.4, precipitation: 1, maxUV: 4, sunrise: rise + shift, sunset: set + shift)
        }
        return Forecast(timeZone: .current, hours: hours, days: days, nextHour: [], fetched: now, sourceName: "", sourceURL: URL(string: "https://open-meteo.com/")!)
    }
}

extension AppModel {
    func forget(_ place: Place) { drop(place.id) }
}
#endif
