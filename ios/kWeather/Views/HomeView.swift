import SwiftUI

extension Reading {
    func object(_ metric: Metric) -> ObjectInput {
        var o = ObjectInput()
        o.form = metric.form(self)
        o.sky = sky
        o.windSpeed = hour.windSpeed
        o.cloudCover = hour.cloudCover
        o.wetness = metric == .rain ? min(1, hour.precipitation / 4) : min(1, 0.35 + hour.precipitation / 6)
        o.humidity = hour.humidity
        o.isHot = isHot
        o.icy = hour.condition == .snow || hour.temperature < -2
        o.pressure = hour.pressure
        o.moonPhase = Moon.phase(on: hour.date)
        return o
    }
}

struct SkyBackground: View {
    var sky: Sky
    var body: some View {
        LinearGradient(stops: [.init(color: Color(sky.top), location: 0), .init(color: Color(sky.bottom), location: 0.72)],
                       startPoint: .top, endPoint: .bottom)
            .ignoresSafeArea()
    }
}

struct HomeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var phase
    @State private var showsPlaces = false
    @State private var hinge = HingeFeed()
    @State private var glass = GlassFeed()
    @State private var light = LightModel()
    @State private var stage = Stage()
    @State private var left: Date?

    private static let waitingSky = Sky(top: Sky.rgb(0x74BDF8), bottom: Sky.rgb(0xE6F4FF), daylight: 1)
    private var sky: Sky { model.reading?.sky ?? Self.waitingSky }
    /// Nobody can see this screen, so nothing on it needs to move.
    private var isCovered: Bool { showsPlaces || phase == .background }

    var body: some View {
        ZStack {
            // While the day plays the sky changes with every frame by itself. But at a full hour the weather may be another one,
            // and then its colour would jump. So it always follows, only more closely.
            SkyBackground(sky: sky).animation(.smooth(duration: model.isPlaying ? 0.25 : 0.6), value: sky)
            // Always there, also while a new place is loading, so that there is only ever one object.
            StageLayer(input: model.reading?.object(model.metric) ?? ObjectInput(form: .sunCloud, sky: sky), stage: stage, hinge: hinge, light: light, glass: glass,
                       particles: model.reading.map { SkyParticles(hour: $0.hour, daylight: sky.daylight) } ?? SkyParticles(),
                       isAsleep: isCovered || model.reading == nil)
                .ignoresSafeArea()
                .opacity(model.reading == nil ? 0 : 1)
                .accessibilityHidden(true)
            if let r = model.reading {
                content(r)
                GlassView(feed: glass, sky: sky, isAsleep: isCovered).ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
            } else {
                waiting
            }
        }
        .environment(light)
        .foregroundStyle(sky.ink)
        .fontDesign(.rounded)
        .preferredColorScheme(sky.isBright ? .light : .dark)
        .sheet(isPresented: $showsPlaces) { PlacesView(sky: sky) }
        // Behind the list of places nobody sees the day play, and it would hold up the sheet.
        .onChange(of: showsPlaces) { _, isShown in if isShown { model.stop() } }
        .onChange(of: guest, initial: true) { old, new in greet(old, new) }
        .onChange(of: phase) { _, now in
            if now == .active {
                // Back after a while: the weather says hello again.
                if let left, Date.now.timeIntervalSince(left) > 600, let guest { SoundBox.shared.playScene(guest.scene, after: 0.4) }
                left = nil
            } else if now == .background {
                // Not already when inactive: the app passes through that at launch, and would silence its own hello.
                left = .now
                SoundBox.shared.hush(andSleep: true)
            }
        }
    }

    // MARK: Sound of the weather

    /// Who is on stage, and where.
    private struct Guest: Equatable { var place: String, scene: String, isNow: Bool }
    private var guest: Guest? {
        guard let r = model.reading, let place = model.place else { return nil }
        return Guest(place: place.id, scene: r.object(model.metric).scene, isNow: model.isNow)
    }

    private func greet(_ old: Guest?, _ new: Guest?) {
        guard let new else { return }
        // At the start both are the same. After that only a new character or a new place is worth a sound.
        let isStart = old == nil || old == new
        guard isStart || old?.scene != new.scene || old?.place != new.place else { return }
        if new.isNow {
            SoundBox.shared.playScene(new.scene, after: isStart ? 0.5 : old?.place != new.place ? 0.35 : 0.12)
        } else {
            // While you move through the day it plays its melody. A new character only says a word in between.
            guard let r = model.reading else { return }
            let voice = model.metric.form(r).voice(isHot: r.isHot)
            SoundBox.shared.play(voice.sound, volume: voice.volume * 0.45)
        }
    }

    // MARK: Main screen

    @ViewBuilder
    private func content(_ r: Reading) -> some View {
        GeometryReader { screen in
            let fold = screen.fold
            if let fold, fold.isHorizontal {
                lakeLayout(r, screen.size, fold.frame, top: screen.frame(in: .global).minY)
            } else if fold != nil || screen.size.width > screen.size.height {
                pagesLayout(r, screen.size, fold, left: screen.frame(in: .global).minX)
            } else {
                stackLayout(r, screen.size)
            }
        }
        .feedsHinge(hinge)
    }

    /// Every normal iPhone, and the outer screen of iPhone Duo.
    private func stackLayout(_ r: Reading, _ size: CGSize) -> some View {
        // The object takes whatever height the text and the curve leave over.
        let side = max(170, min(size.width - 40, size.height - 455, 460))
        return ScrollViewReader { scroller in
            ScrollView {
                VStack(spacing: 0) {
                    VStack(spacing: 0) {
                        header
                        Spacer(minLength: 0)
                        object(r, .stack).frame(width: side, height: side)
                        Spacer(minLength: 0)
                        numbers(r)
                    }
                    .frame(height: max(585, size.height - 40))
                    .id("top")
                    details(r, scroller)
                }
                .padding(.horizontal, 20)
            }
            .scrollIndicators(.hidden)
            .onScrollPhaseChange { _, phase in stage.isScrolling = phase.isScrolling }
        }
    }

    /// iPhone Duo standing on a table: the object floats above the fold and the lower half is its lake.
    private func lakeLayout(_ r: Reading, _ size: CGSize, _ fold: CGRect, top: CGFloat) -> some View {
        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                object(r, .lake, fold: top + fold.midY)
                header.padding(.horizontal, 20)
            }
            .frame(height: fold.minY)
            // Too low for one below the other, but wide enough for both: numbers on the left, days on the right.
            HStack(spacing: 24) {
                numbers(r, withTabs: false).modifier(PageTurn(hinge: hinge, isHorizontal: true))
                table(r)
            }
            .padding(.horizontal, 20)
            .frame(maxHeight: .infinity)
            .padding(.top, fold.height)
            MetricTabs(sky: sky, spread: .full(gap: 0)).padding(.horizontal, 12).padding(.vertical, 8)
        }
    }

    /// iPhone Duo open or held like a book, and any iPhone on its side: the object on the left, the numbers
    /// on the right, and all the tabs along the bottom of the whole screen.
    private func pagesLayout(_ r: Reading, _ size: CGSize, _ fold: Fold?, left inset: CGFloat) -> some View {
        let left = fold?.frame.minX ?? size.width / 2, gap = fold?.frame.width ?? 0
        return VStack(spacing: 0) {
            HStack(spacing: gap) {
                VStack(spacing: 0) {
                    header.padding(.horizontal, 20)
                    object(r, .pages, fold: fold.map { inset + $0.frame.midX }).frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(width: left)
                if size.height > 540 {
                    // The value and the curve stay where they are. Only the days scroll.
                    VStack(spacing: 10) {
                        numbers(r, withTabs: false).padding(.top, 10).modifier(PageTurn(hinge: hinge, isHorizontal: false))
                        sky.line.frame(height: 1)
                        table(r)
                    }
                    .padding(.horizontal, 20)
                } else {
                    everything(r, size)
                }
            }
            MetricTabs(sky: sky, spread: .full(gap: gap)).padding(.horizontal, 12).padding(.vertical, 8)
        }
    }

    /// The days alone, for a page where the numbers stay in view.
    private func table(_ r: Reading) -> some View {
        ScrollView {
            DetailSections(reading: r, top: 0) {}.equatable()
        }
        .scrollIndicators(.hidden)
        .onScrollPhaseChange { _, phase in stage.isScrolling = phase.isScrolling }
    }

    /// An iPhone on its side is too low to keep anything in place, so all of it scrolls.
    private func everything(_ r: Reading, _ size: CGSize) -> some View {
        ScrollViewReader { scroller in
            ScrollView {
                VStack(spacing: 0) {
                    numbers(r, withTabs: false).padding(.top, max(12, (size.height - 60 - 320) / 2)).id("top")
                    details(r, scroller)
                }
                .padding(.horizontal, 20)
            }
            .scrollIndicators(.hidden)
            .onScrollPhaseChange { _, phase in stage.isScrolling = phase.isScrolling }
        }
    }

    /// Only a frame for the object. The stage behind everything draws it there.
    private func object(_ r: Reading, _ layout: Stage.Layout, fold: CGFloat? = nil) -> some View {
        ObjectPad(stage: stage, layout: layout, fold: fold)
            .accessibilityElement()
            .accessibilityLabel(model.metric.form(r).title)
            .accessibilityHint("Drag to move it, tap to play")
    }

    private func numbers(_ r: Reading, withTabs: Bool = true) -> some View {
        VStack(spacing: 0) {
            ReadingText(reading: r)
            DayCurve(reading: r).frame(height: 96).padding(.top, 8)
            if withTabs { MetricTabs(sky: sky).padding(.top, 6) }
        }
    }

    private func details(_ r: Reading, _ scroller: ScrollViewProxy) -> some View {
        DetailSections(reading: r) { withAnimation(.smooth) { scroller.scrollTo("top", anchor: .top) } }.equatable()
    }

    private var header: some View {
        HStack(spacing: 6) {
            Button { showsPlaces = true } label: {
                HStack(spacing: 7) {
                    if model.place?.isCurrent == true { Image(systemName: "location.fill").font(.footnote) }
                    Text(model.place?.name ?? "").font(.title3.bold()).lineLimit(1)
                }
                .frame(minHeight: 44)
            }
            .accessibilityHint("Opens your places")
            Spacer()
            Button { showsPlaces = true } label: {
                Image(systemName: "magnifyingglass").font(.title3.weight(.semibold)).frame(width: 44, height: 44)
            }
            .accessibilityLabel("Search for a place")
        }
        .buttonStyle(.plain)
    }

    // MARK: Before the first forecast

    private var waiting: some View {
        VStack(spacing: 14) {
            ObjectView(input: ObjectInput(form: .sunCloud, sky: sky)).frame(width: 280, height: 280)
            if let place = model.place {
                if model.failed.contains(place.id) {
                    Text("Couldn't load the weather").font(.title3.bold())
                    Text("Check your connection, then try again.")
                    pill("Try again") { model.retry() }
                } else {
                    Text(place.name).font(.title3.bold())
                    ProgressView().tint(sky.ink)
                }
            } else if model.location == .denied {
                Text("Where should I look?").font(.title3.bold())
                Text("Location is off for this app. Search for a place, or allow location in Settings.").multilineTextAlignment(.center)
                pill("Search for a place") { showsPlaces = true }
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
                .frame(minHeight: 44)
            } else if model.location == .failed {
                Text("Couldn't find where you are").font(.title3.bold())
                pill("Try again") { model.locate() }
                pill("Search for a place") { showsPlaces = true }
            } else {
                Text("Finding where you are").font(.title3.bold())
                ProgressView().tint(sky.ink)
            }
        }
        .padding(28)
    }

    private func pill(_ title: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .fontWeight(.semibold)
            .padding(.horizontal, 22)
            .frame(minHeight: 48)
            .background(sky.glass, in: Capsule(style: .circular))
            .buttonStyle(.plain)
    }
}

/// The number casts a soft shadow away from the sun. Only this follows the light, so dragging the sun redraws nothing else.
private struct SunShadow: ViewModifier {
    @Environment(LightModel.self) private var light
    var colour: Color?

    func body(content: Content) -> some View {
        content.shadow(color: colour ?? .clear, radius: colour == nil ? 0 : 7, x: colour == nil ? 0 : -light.offset.dx * 34, y: colour == nil ? 0 : 7 + light.offset.dy * 18)
    }
}

/// The big number and the two lines under it. Swipe sideways for the next place.
struct ReadingText: View {
    @Environment(AppModel.self) private var model
    var reading: Reading

    var body: some View {
        let metric = model.metric, value = metric.value(reading), sky = reading.sky
        VStack(spacing: 2) {
            HStack(spacing: 6) {
                Button { model.togglePlay() } label: {
                    Image(systemName: model.isPlaying ? "pause.fill" : "play.fill")
                        .font(.footnote).frame(width: 46, height: 34).background(sky.glass, in: Capsule(style: .circular))
                        .contentShape(.rect.inset(by: -6))
                }
                .accessibilityLabel(model.isPlaying ? "Pause" : "Play the day")
                Button { model.backToNow() } label: {
                    Text(timeLabel).font(.subheadline.weight(.semibold)).monospacedDigit()
                        .padding(.horizontal, 14).frame(height: 34)
                        .background(model.isNow ? .clear : sky.glass, in: Capsule(style: .circular))
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .opacity(model.isNow ? 0.6 : 1)
                        .contentShape(.rect.inset(by: -6))
                }
                .allowsHitTesting(!model.isNow)
            }
            .buttonStyle(.plain)

            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value)
                    .font(.system(size: value.count > 3 || metric.unit != nil ? 82 : 112, weight: .semibold))
                    .tracking(-3)
                    .contentTransition(.numericText())
                    .modifier(SunShadow(colour: castsShadow ? Color(sky.top * 0.55).opacity(0.34) : nil))
                if let unit = metric.unit { Text(unit).font(.title3.bold()) }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .frame(height: 112)
            .animation(.snappy(duration: 0.35), value: value)

            Text(metric.quip(reading)).font(.title3.bold()).contentTransition(.opacity).lineLimit(1).minimumScaleFactor(0.7)
            Text(metric.facts(reading)).font(.subheadline.weight(.medium)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)

            PlaceDots(places: model.places, place: model.place).equatable()
        }
        .frame(maxWidth: .infinity)
        .contentShape(.rect)
        .simultaneousGesture(DragGesture(minimumDistance: 30).onEnded { g in
            guard abs(g.translation.width) > 45, abs(g.translation.width) > abs(g.translation.height) * 1.5 else { return }
            let isNext = g.translation.width < 0
            if model.places.count > 1 { SoundBox.shared.play(isNext ? .next : .back, volume: 0.7) }
            model.step(isNext ? 1 : -1)
        })
        .accessibilityAction(named: "Next place") { model.step(1) }
        .accessibilityAction(named: "Previous place") { model.step(-1) }
        .sensoryFeedback(.impact(flexibility: .soft), trigger: model.place?.id)
    }

    private var castsShadow: Bool { [.sun, .sunCloud].contains(model.metric.form(reading)) }

    private var timeLabel: String {
        if model.isNow { return "Now" }
        var style = Date.FormatStyle().weekday(.wide)
        style.timeZone = reading.forecast.timeZone
        let today = reading.forecast.dayIndex(for: model.now) == reading.forecast.dayIndex(for: model.date)
        return "\(today ? "Today" : model.date.formatted(style)) \(reading.time(model.date))  ·  Back to now"
    }
}

/// One dot for each place.
private struct PlaceDots: View, Equatable {
    var places: [Place]
    var place: Place?

    var body: some View {
        HStack(spacing: 6) {
            ForEach(places) { p in
                let on = p.id == place?.id
                Capsule().frame(width: on ? 16 : 6, height: 6).opacity(on ? 1 : 0.25)
            }
        }
        .frame(height: 16)
        .opacity(places.count > 1 ? 1 : 0)
        .animation(.snappy, value: place)
        .accessibilityHidden(true)
    }
}

extension View {
    /// Rows that run past the screen fade out there instead of being cut through a word.
    func fadesAtTheSides() -> some View {
        mask {
            HStack(spacing: 0) {
                LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing).frame(width: 20)
                Color.black
                LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: 44)
            }
        }
    }
}

struct MetricTabs: View {
    @Environment(AppModel.self) private var model
    var sky: Sky
    enum Spread: Equatable {
        case scrolls
        /// All of them side by side. `gap` keeps the fold of an iPhone Duo free.
        case full(gap: CGFloat)
    }
    var spread = Spread.scrolls

    var body: some View {
        if case .full(let gap) = spread {
            let all = Metric.allCases
            HStack(spacing: gap) {
                row(Array(all.prefix(all.count / 2)))
                row(Array(all.suffix(all.count - all.count / 2)))
            }
            .sensoryFeedback(.selection, trigger: model.metric)
        } else {
            scrolling
        }
    }

    private func row(_ metrics: [Metric]) -> some View {
        HStack(spacing: 2) {
            ForEach(metrics) { m in
                tab(m, isWide: true) { choose(m) }
            }
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
    }

    /// Each tab knocks on the same block of wood, a little higher from left to right.
    private func choose(_ m: Metric) {
        guard m != model.metric else { return }
        model.metric = m
        let steps = [0.0, 2, 4, 7, 9, 12, 14, 16]
        let i = Metric.allCases.firstIndex(of: m) ?? 0
        SoundBox.shared.play(.tab, volume: 0.8, pitch: steps[min(i, steps.count - 1)] - 5)
    }

    private func tab(_ m: Metric, isWide: Bool = false, action: @escaping () -> Void) -> some View {
        let on = m == model.metric
        return Button(action: action) {
            Text(isWide ? m.shortTitle : m.title)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .padding(.horizontal, isWide ? 6 : 15)
                .frame(maxWidth: isWide ? .infinity : nil)
                .frame(height: 44)
                .foregroundStyle(on ? Color(sky.bottom) : sky.ink)
                .background(on ? sky.ink : .clear, in: Capsule(style: .circular))
                .contentShape(.capsule)
        }
        .accessibilityLabel(m.title)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var scrolling: some View {
        ScrollViewReader { scroller in
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    ForEach(Metric.allCases) { m in
                        tab(m) {
                            choose(m)
                            withAnimation(.smooth) { scroller.scrollTo(m, anchor: .center) }
                        }
                        .id(m)
                    }
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 20)
            }
            .scrollIndicators(.hidden)
            .fadesAtTheSides()
            .padding(.horizontal, -20)
        }
        .sensoryFeedback(.selection, trigger: model.metric)
    }
}
