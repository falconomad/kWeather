import Foundation
import Observation
import QuartzCore
import WidgetKit

@MainActor
@Observable
final class AppModel {
    enum LocationState { case unknown, searching, found, denied, failed }

    // Places
    private(set) var current: Place?
    private(set) var saved: [Place]
    private(set) var selectedID: String
    private(set) var visiting: Place?          // opened from search, not saved
    private(set) var location = LocationState.unknown

    // Weather
    private(set) var forecasts: [String: Forecast] = [:] { didSet { renew() } }
    private(set) var failed: Set<String> = []
    private(set) var now = Date.now { didSet { renew() } }

    // What is on screen
    var metric = Metric.weather
    private(set) var picked: Date? { didSet { renew() } }      // nil means now
    private(set) var isPlaying = false
    var unit: TemperatureUnit { didSet { store.set(unit.rawValue, forKey: "unit"); tellWidgets(); renew() } }

    @ObservationIgnored private let source: any WeatherSource
    @ObservationIgnored private let finder = LocationService()
    @ObservationIgnored private let store = UserDefaults.standard
    @ObservationIgnored private var loading: Set<String> = []
    @ObservationIgnored private let ticker = Ticker()
    @ObservationIgnored private var clock: Task<Void, Never>?

    init(source: any WeatherSource) {
        self.source = source
        let store = UserDefaults.standard
        func read<T: Decodable>(_ key: String, _ type: T.Type) -> T? {
            store.data(forKey: key).flatMap { try? JSONDecoder().decode(type, from: $0) }
        }
        saved = read("saved", [Place].self) ?? []
        current = read("current", Place.self)
        selectedID = "current"
        unit = store.string(forKey: "unit").flatMap(TemperatureUnit.init) ?? .celsius
        finder.onResult = { [weak self] outcome in
            Task { @MainActor in self?.located(outcome) }
        }
        arrange()
    }

    // MARK: Reading

    // The screen asks for these many times in every frame while the day plays. So they are worked out once, when something changes.
    private(set) var places: [Place] = []
    private(set) var place: Place?
    private(set) var reading: Reading?
    @ObservationIgnored private var placeID = ""

    var forecast: Forecast? { forecasts[placeID] }
    var date: Date { picked ?? now }
    var isNow: Bool { picked == nil }

    /// After every change of the places or the chosen one.
    private func arrange() {
        var list = (current.map { [$0] } ?? []) + saved
        if let visiting, !list.contains(where: { $0.id == visiting.id }) { list.append(visiting) }
        if list != places { places = list }
        let chosen = list.first { $0.id == selectedID } ?? list.first
        placeID = chosen?.id ?? ""
        if chosen != place { place = chosen }
        renew()
    }

    private func renew() { reading = forecast.flatMap { look(at: $0, date) } }

    func reading(for place: Place) -> Reading? { forecasts[place.id].flatMap { look(at: $0, now) } }

    private func look(at f: Forecast, _ date: Date) -> Reading? {
        f.reading(at: date, unit: unit)
    }

    /// 0...24 within the shown day.
    var hourOfDay: Double {
        guard let r = reading else { return 0 }
        return min(24, max(0, date.timeIntervalSince(r.day.start) / 3600))
    }

    // MARK: Widgets

    /// The widgets run on their own. They only need to know the places and the unit.
    private func tellWidgets() {
        let list = (current.map { [$0] } ?? []) + saved
        guard SharedStore.update(places: list, unit: unit) else { return }
        wakeWidgets()
    }

    /// Several places often arrive together. The widgets only need to hear about it once.
    @ObservationIgnored private var waking: Task<Void, Never>?
    private func wakeWidgets() {
        waking?.cancel()
        waking = Task {
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            WidgetCenter.shared.reloadAllTimelines()
            waking = nil
        }
    }

    /// A tap on a widget opens its place and its measure.
    func open(_ url: URL) {
        guard let link = WidgetLink(url) else { return }
        if let found = places.first(where: { $0.id == link.place }) { open(found) }
        if let wanted = link.metric { metric = wanted }
    }

    // MARK: Actions

    func becameActive() {
        now = .now
        tellWidgets()
        locate()
        refresh()
        clock?.cancel()
        clock = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60))
                guard !Task.isCancelled else { return }
                self?.now = .now
                self?.refresh()
            }
        }
    }

    /// Nothing runs while the app is not in front.
    func becameInactive() {
        // Whatever the widgets still have to hear, they hear now. In a moment the app is asleep.
        if let waking, !waking.isCancelled { waking.cancel(); WidgetCenter.shared.reloadAllTimelines() }
        waking = nil
        clock?.cancel()
        clock = nil
        stop()
    }

    @ObservationIgnored private var lastFix = Date.distantPast
    func locate() {
        // A phone rarely moves to another town within ten minutes.
        guard location != .found || Date.now.timeIntervalSince(lastFix) > 600 else { return }
        if location != .found { location = .searching }
        #if !MEASURE
        finder.request()
        #endif
    }

    private func located(_ outcome: LocationService.Outcome) {
        switch outcome {
        case .found(let found):
            let place = found.named(like: current)
            lastFix = .now
            location = .found
            // Every fix differs by a few metres. Within about a kilometre it is still the same place.
            if let old = current, old.name == place.name, abs(old.latitude - place.latitude) + abs(old.longitude - place.longitude) < 0.015 {
                refresh()
                return
            }
            // A move of more than about 3 km needs a new forecast.
            if let old = current, !place.isNear(old) { forecasts["current"] = nil }
            current = place
            arrange()
            save(place, "current")
            tellWidgets()
            refresh()
        case .denied: location = .denied
        case .failed: location = current == nil ? .failed : .found
        }
    }

    func refresh() {
        for place in places where !loading.contains(place.id) {
            // First what the phone still knows, so that there is weather at once.
            if forecasts[place.id] == nil, place.id == self.place?.id, let known = WeatherCache.stored(place.latitude, place.longitude, younger: 21_600) { forecasts[place.id] = known }
            // The place on screen is kept fresh. The others only need to be right when they are opened.
            let age: TimeInterval = place.id == self.place?.id ? 900 : 3600
            if let f = forecasts[place.id], now.timeIntervalSince(f.fetched) < age { continue }
            load(place)
        }
    }

    private func load(_ place: Place) {
        loading.insert(place.id)
        Task {
            // Another place may still be known from an hour ago or from a widget. Reading that doesn't hold up the screen.
            if forecasts[place.id] == nil, place.id != self.place?.id,
               let known = await Task.detached(operation: { WeatherCache.stored(place.latitude, place.longitude, younger: 3600) }).value {
                loading.remove(place.id)
                if hasMoved(place) { refresh() } else { forecasts[place.id] = known }
                return
            }
            do {
                let fresh = try await source.forecast(latitude: place.latitude, longitude: place.longitude)
                if hasMoved(place) { loading.remove(place.id); refresh(); return }
                forecasts[place.id] = fresh
                failed.remove(place.id)
                // The widgets show the same weather as the app, also between their own visits.
                if place.id == "current" || saved.contains(where: { $0.id == place.id }) { wakeWidgets() }
            } catch {
                if hasMoved(place) { loading.remove(place.id); refresh(); return }
                failed.insert(place.id)
            }
            loading.remove(place.id)
        }
    }

    /// The phone may have found itself in another town while the weather was on its way. Then that weather belongs to the old one.
    private func hasMoved(_ place: Place) -> Bool {
        guard let known = places.first(where: { $0.id == place.id }) else { return false }
        return !known.isNear(place)
    }

    func retry() { failed = []; refresh() }

    #if MEASURE
    /// As if this place needed new weather, while the old one is still on screen.
    func drop(_ id: String) { forecasts[id]?.fetched = .distantPast }
    #endif

    func open(_ place: Place) {
        stop()
        if !places.contains(where: { $0.id == place.id }) { visiting = place }
        selectedID = place.id
        picked = nil
        arrange()
        refresh()
    }

    func step(_ by: Int) {
        guard places.count > 1, let i = places.firstIndex(where: { $0.id == place?.id }) else { return }
        open(places[(i + by + places.count) % places.count])
    }

    func isSaved(_ place: Place) -> Bool { saved.contains { $0.id == place.id } }
    func toggleSaved(_ place: Place) {
        if isSaved(place) { saved.removeAll { $0.id == place.id } } else { saved.append(place) }
        arrange()
        save(saved, "saved")
        tellWidgets()
        refresh()
    }

    func scrub(to hour: Double) {
        guard let day = reading?.day, let end = forecast?.lastQuarter(of: day) else { return }
        stop()
        picked = min(end, day.start.addingTimeInterval(max(0, hour) * 3600))
    }
    func show(day: DayWeather) {
        stop()
        picked = day.start == forecast?.days[forecast?.dayIndex(for: now) ?? 0].start ? nil : day.start.addingTimeInterval(13 * 3600)
    }
    func backToNow() { stop(); picked = nil }

    /// Plays the shown day like a timelapse.
    func togglePlay() {
        if isPlaying { return stop() }
        guard let day = reading?.day, let end = forecast?.lastQuarter(of: day) else { return }
        if hourOfDay > 22 { picked = day.start } else { picked = date }
        isPlaying = true
        ticker.start { [weak self] seconds in
            guard let self, self.isPlaying, let at = self.picked else { return }
            self.picked = min(end, at.addingTimeInterval(min(seconds, 0.1) * 2.1 * 3600))
            if self.picked == end { self.stop() }
        }
    }
    func stop() {
        ticker.stop()
        if isPlaying { isPlaying = false }
    }

    private func save<T: Encodable>(_ value: T, _ key: String) { store.set(try? JSONEncoder().encode(value), forKey: key) }
}

/// Calls once for every picture of the screen, in step with it. A timer would drift, and some pictures would be shown twice.
@MainActor
final class Ticker: NSObject {
    private var link: CADisplayLink?
    private var last: CFTimeInterval?
    private var work: ((Double) -> Void)?

    func start(_ work: @escaping (Double) -> Void) {
        stop()
        self.work = work
        let link = CADisplayLink(target: self, selector: #selector(tick))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    func stop() {
        link?.invalidate()
        link = nil
        last = nil
        work = nil
    }

    @objc private func tick(_ link: CADisplayLink) {
        defer { last = link.targetTimestamp }
        if let last { work?(link.targetTimestamp - last) }
    }
}
