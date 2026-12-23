import Foundation

/// What the app tells its widgets: the places and the unit. It lives in the App Group that both belong to.
enum SharedStore {
    private static var defaults: UserDefaults {
        let id = (Bundle.main.bundleIdentifier ?? "").replacingOccurrences(of: ".widgets", with: "")
        return UserDefaults(suiteName: "group." + id) ?? .standard
    }

    /// My location first, then the saved places.
    static var places: [Place] {
        defaults.data(forKey: "places").flatMap { try? JSONDecoder().decode([Place].self, from: $0) } ?? []
    }

    static var unit: TemperatureUnit {
        defaults.string(forKey: "unit").flatMap(TemperatureUnit.init) ?? .celsius
    }

    /// True if anything has changed.
    static func update(places new: [Place], unit newUnit: TemperatureUnit) -> Bool {
        guard new != places || newUnit != unit else { return false }
        defaults.set(try? JSONEncoder().encode(new), forKey: "places")
        defaults.set(newUnit.rawValue, forKey: "unit")
        return true
    }
}

/// The address a widget opens in the app.
struct WidgetLink {
    var place: String
    var metric: Metric?

    init(place: String, metric: Metric?) {
        self.place = place
        self.metric = metric
    }

    init?(_ url: URL) {
        guard url.scheme == "kweather", let parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        func value(_ name: String) -> String? { parts.queryItems?.first { $0.name == name }?.value }
        place = value("place") ?? "current"
        metric = value("metric").flatMap(Metric.init)
    }

    var url: URL? {
        var parts = URLComponents()
        parts.scheme = "kweather"
        parts.host = "open"
        parts.queryItems = [URLQueryItem(name: "place", value: place), URLQueryItem(name: "metric", value: metric?.rawValue)]
        return parts.url
    }
}
