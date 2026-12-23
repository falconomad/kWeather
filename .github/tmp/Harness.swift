import SwiftUI
import CoreText
import WidgetKit

@main struct Harness: App {
    init() { for f in ["Once", "Rest", "Even"] { if let u = Bundle.main.url(forResource: "KWShutter\(f)-Regular", withExtension: "ttf") { CTFontManagerRegisterFontsForURL(u as CFURL, .process, nil) } } }
    var body: some Scene { WindowGroup { Root() } }
}
struct Root: View {
    @State private var model = AppModel(source: OpenMeteoSource())
    let page = ProcessInfo.processInfo.environment["PAGE"] ?? "widgets"
    func reading(_ c: Condition, _ mm: Double, _ hour: Int, _ temp: Double) -> Reading {
        let start = Calendar.current.startOfDay(for: .now)
        let hours = (0..<240).map { HourWeather(date: start + Double($0) * 3600, temperature: temp + sin(Double($0) / 4), feelsLike: temp - 3, dewPoint: 0, humidity: 0.8, precipitation: mm, chance: 0.7, cloudCover: 0.8, visibility: 9, pressure: 1005, windSpeed: 14, windGust: 20, windDirection: 0, uvIndex: 0, condition: c) }
        let days = (0..<10).map { d -> DayWeather in let s = start + Double(d) * 86400
            return DayWeather(start: s, low: temp - 3 - Double(d % 3), high: temp + 3 + Double(d % 4), condition: Condition.allCases[d % 8], chance: d % 2 == 0 ? 0.7 : 0.1, precipitation: 1, maxUV: 1, sunrise: d == 8 ? nil : s + 8 * 3600 + 960, sunset: d == 8 ? nil : s + 15 * 3600 + 3240 + Double(d) * 60) }
        let f = Forecast(timeZone: .current, hours: hours, days: days, nextHour: [], fetched: .now, sourceName: "Open-Meteo.com", sourceURL: URL(string: "https://open-meteo.com/")!)
        return f.reading(at: start + Double(hour) * 3600, unit: .celsius)!
    }
    func entry(_ r: Reading) -> WeatherEntry<WeatherIntent> {
        WeatherEntry(date: .now, choice: WeatherIntent(), placeID: "x", reading: r, clock: Date(timeIntervalSince1970: (Date.now.timeIntervalSince1970 / 20).rounded(.down) * 20 - 600), isLive: true)
    }
    func box<V: View>(_ r: Reading, _ w: CGFloat, _ h: CGFloat, @ViewBuilder _ v: () -> V) -> some View {
        v().frame(width: w, height: h).foregroundStyle(r.sky.ink).background(Backdrop(sky: r.sky, cast: r.cast(.weather))).clipShape(RoundedRectangle(cornerRadius: 22))
    }
    var body: some View {
        if page == "days" {
            let r = reading(.partly, 0, 12, 7)
            ScrollView { DetailSections(reading: r, scrollToTop: {}).padding(.horizontal, 20) }.foregroundStyle(r.sky.ink).background(Color(r.sky.bottom)).environment(model)
        } else {
            let snow = reading(.snow, 1, 12, -1), night = reading(.snow, 1, 21, -3), rain = reading(.rain, 3, 12, 7), wet = reading(.rain, 0.5, 21, 7)
            VStack(spacing: 14) {
                box(snow, 350, 366) { Spacious(entry: entry(snow), reading: snow) }
                HStack(spacing: 14) {
                    box(rain, 168, 168) { VStack(spacing: 0) { Player(entry: entry(rain), reading: rain, metric: .weather).padding(.top, 8); Big(text: "7°", size: 46) }.padding(.bottom, 10) }
                    box(night, 168, 168) { VStack(spacing: 0) { Player(entry: entry(night), reading: night, metric: .weather).padding(.top, 8); Big(text: "−3°", size: 46) }.padding(.bottom, 10) }
                }
                box(wet, 350, 168) { Player(entry: entry(wet), reading: wet, metric: .weather).frame(width: 140).padding(8) }
            }
        }
    }
}
// second look
