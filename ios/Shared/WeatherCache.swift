import Foundation

/// The last answer of the weather service, kept on the phone for the app and its widgets together.
/// So the app opens with weather on screen, works without a connection, and the radio stays off when one of them has just asked.
enum WeatherCache {
    private static let folder: URL = {
        let id = "group." + (Bundle.main.bundleIdentifier ?? "").replacingOccurrences(of: ".widgets", with: "")
        let base = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id) ?? FileManager.default.temporaryDirectory
        let folder = base.appendingPathComponent("Weather", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }()

    /// What was read last. Several widgets wake up together and ask for the same place, so it is only worked out once for all of them.
    /// Not for longer than half a minute, because the line of the next hour begins at the moment of reading.
    private struct Last { var file: URL, date: Date, read: Date, forecast: Forecast }
    private static var last: Last?
    private static let lock = NSLock()

    /// The stored forecast and when it was fetched, if it is younger than `age` seconds.
    static func stored(_ latitude: Double, _ longitude: Double, younger age: TimeInterval) -> Forecast? {
        let file = file(latitude, longitude)
        lock.lock()
        defer { lock.unlock() }
        guard let date = (try? FileManager.default.attributesOfItem(atPath: file.path))?[.modificationDate] as? Date,
              Date.now.timeIntervalSince(date) < age else { return nil }
        if let last, last.file == file, last.date == date, Date.now.timeIntervalSince(last.read) < 30 { return last.forecast }
        guard let data = try? Data(contentsOf: file),
              var forecast = try? OpenMeteoSource.decode(data, now: .now) else { return nil }
        forecast.fetched = date
        last = Last(file: file, date: date, read: .now, forecast: forecast)
        return forecast
    }

    static func keep(_ data: Data, _ latitude: Double, _ longitude: Double) {
        try? data.write(to: file(latitude, longitude), options: .atomic)
        tidyUp()
    }

    /// Places nobody has looked at for a week don't need to stay on the phone.
    private static func tidyUp() {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        for file in files {
            guard let date = try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate, Date.now.timeIntervalSince(date) > 604_800 else { continue }
            try? FileManager.default.removeItem(at: file)
        }
    }

    private static func file(_ latitude: Double, _ longitude: Double) -> URL {
        folder.appendingPathComponent(String(format: "%.2f_%.2f.json", latitude, longitude))
    }
}
