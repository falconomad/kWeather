import MapKit
import SwiftUI

struct PlacesView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var search = PlaceSearch()
    @State private var text = ""
    @State private var opening = false
    @State private var notFound = false
    @State private var showsGallery = false
    @AppStorage(SoundBox.onKey) private var hasSound = true
    @AppStorage(SoundBox.alwaysKey) private var hasSoundInSilentMode = false
    var sky: Sky

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            List {
                Group {
                    if text.isEmpty {
                        if model.current == nil {
                            Button { model.locate() } label: { Label(locationText, systemImage: "location.fill").frame(minHeight: 44) }
                        }
                        ForEach(model.places) { place in row(place) }
                        Section {
                            Picker("Temperature", selection: $model.unit) {
                                Text("°C").tag(TemperatureUnit.celsius)
                                Text("°F").tag(TemperatureUnit.fahrenheit)
                            }
                            Toggle("Sounds", isOn: $hasSound)
                            if hasSound { Toggle("Also in silent mode", isOn: $hasSoundInSilentMode) }
                            Button("Meet the characters") { showsGallery = true }
                        }
                    } else {
                        if notFound { Text("Couldn't open this place. Check your connection.") }
                        ForEach(search.results, id: \.self) { result in
                            Button { open(result) } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(result.title).font(.headline)
                                    if !result.subtitle.isEmpty { Text(result.subtitle).font(.subheadline) }
                                }
                                .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                                .contentShape(.rect)
                            }
                        }
                        if search.failed && search.results.isEmpty { Text("Search isn't available. Check your connection.") }
                    }
                }
                .listRowBackground(Color.clear)
                .listRowSeparatorTint(sky.line)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .buttonStyle(.plain)
            .background(SkyBackground(sky: sky))
            .foregroundStyle(sky.ink)
            .disabled(opening)
            .navigationTitle("Places")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .searchable(text: $text, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search for a city")
            .onChange(of: text) { _, new in notFound = false; search.update(new) }
            .onChange(of: hasSound) { _, isOn in if !isOn { SoundBox.shared.hush() } }
            .onChange(of: hasSoundInSilentMode) { _, _ in SoundBox.shared.settingsChanged() }
            .sheet(isPresented: $showsGallery) { FormGallery() }
        }
        .fontDesign(.rounded)
        .preferredColorScheme(sky.isBright ? .light : .dark)
    }

    private var locationText: String {
        switch model.location {
        case .denied: return "Location is off. Allow it in Settings"
        case .failed: return "Couldn't find you. Try again"
        default: return "Use my current location"
        }
    }

    private func row(_ place: Place) -> some View {
        HStack {
            Button { model.open(place); dismiss() } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(place.name).font(.title3.bold())
                        Text(place.isCurrent ? "Current location" : place.detail).font(.subheadline)
                    }
                    Spacer()
                    if let r = model.reading(for: place) {
                        ConditionIcon(condition: r.hour.condition, isDay: r.isDay)
                        Text(model.unit.text(r.hour.temperature)).font(.title2.weight(.semibold)).monospacedDigit().frame(minWidth: 54, alignment: .trailing)
                    }
                }
                .frame(minHeight: 60)
                .contentShape(.rect)
            }
            if !place.isCurrent {
                Button { model.toggleSaved(place) } label: {
                    Image(systemName: model.isSaved(place) ? "bookmark.fill" : "bookmark").frame(width: 44, height: 44)
                }
                .accessibilityLabel(model.isSaved(place) ? "Remove \(place.name)" : "Save \(place.name)")
            }
        }
    }

    private func open(_ result: MKLocalSearchCompletion) {
        opening = true
        notFound = false
        Task {
            if let place = await search.place(for: result) {
                if !model.isSaved(place) { model.toggleSaved(place) }
                model.open(place)
                dismiss()
            } else {
                notFound = true
                AccessibilityNotification.Announcement("Couldn't open this place. Check your connection.").post()
            }
            opening = false
        }
    }
}

/// Every form on one screen, to judge the look without waiting for the weather.
struct FormGallery: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @State private var form = Form.sun
    @State private var night = false
    @State private var extreme = false
    @State private var stage = Stage()
    @State private var hinge = HingeFeed()
    @State private var glass = GlassFeed()
    @State private var light = LightModel()

    private var sky: Sky {
        let c: Condition
        switch form {
        case .sunCloud, .moonCloud: c = .partly
        case .cloud: c = .cloudy
        case .rain: c = .rain
        case .storm: c = .storm
        case .snowflake: c = .snow
        case .pinwheel: c = .wind
        case .fog: c = .fog
        default: c = .clear
        }
        let dark = night || form == .moon || form == .moonCloud, pair = Sky.colours(c, night: dark)
        return Sky(top: pair.0, bottom: pair.1, daylight: dark ? 0 : 1)
    }

    /// Extreme: great heat, a downpour, a gale, dry air or low pressure.
    private var example: ObjectInput {
        var o = ObjectInput(form: form, sky: sky, windSpeed: extreme ? 75 : 24)
        o.isHot = extreme
        o.wetness = extreme ? 1 : 0.3
        o.humidity = extreme ? 0.12 : 0.6
        o.pressure = extreme ? 990 : 1018
        return o
    }

    var body: some View {
        VStack(spacing: 18) {
            HStack { Spacer(); Button("Done") { dismiss() }.fontWeight(.semibold).frame(minHeight: 44) }
            Spacer()
            ObjectPad(stage: stage, layout: .stack, fold: nil).aspectRatio(1, contentMode: .fit).frame(maxWidth: 460)
            Text(form.title).font(.largeTitle.bold())
            Spacer()
            Toggle("Extreme weather", isOn: $extreme).disabled(![.sun, .sunCloud, .rain, .pinwheel, .drop, .dial].contains(form))
            Toggle("Night", isOn: $night).disabled(form == .moon || form == .moonCloud)
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    ForEach(Form.allCases) { f in
                        Button(f.title) { form = f }
                            .fontWeight(.semibold).padding(.horizontal, 15).frame(height: 44)
                            .foregroundStyle(f == form ? Color(sky.bottom) : sky.ink)
                            .background(f == form ? sky.ink : .clear, in: Capsule(style: .circular))
                    }
                }
                .padding(.horizontal, 20)
            }
            .scrollIndicators(.hidden)
            .fadesAtTheSides()
            .padding(.horizontal, -20)
        }
        .padding(20)
        .buttonStyle(.plain)
        .fontDesign(.rounded)
        .foregroundStyle(sky.ink)
        // The object is drawn behind the whole sheet, so its light never stops at a frame.
        .background {
            ZStack {
                SkyBackground(sky: sky).animation(.smooth, value: sky)
                StageLayer(input: example, stage: stage, hinge: hinge, light: light, glass: glass, isAsleep: phase == .background)
                    .ignoresSafeArea()
            }
        }
        // Everyone introduces themselves.
        .onChange(of: example.scene, initial: true) { _, scene in SoundBox.shared.playScene(scene, after: 0.2) }
        .onDisappear { SoundBox.shared.hush() }
        .overlay { GlassView(feed: glass, sky: sky, isAsleep: phase == .background).ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true) }
        .preferredColorScheme(sky.isBright ? .light : .dark)
    }
}
