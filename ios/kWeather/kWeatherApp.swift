import SwiftUI

@main
struct KWeatherApp: App {
    #if MEASURE
    @State private var model = AppModel(source: Measure.source)
    #else
    @State private var model = AppModel(source: OpenMeteoSource())
    #endif
    @Environment(\.scenePhase) private var phase
    private let sounds = SoundBox.shared        // gets ready while the app starts

    init() { Studio.warmUp() }

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environment(model)
                .onOpenURL { model.open($0) }
                #if MEASURE
                .task { Measure.run(model) }
                #endif
                .onChange(of: phase, initial: true) { _, now in
                    if now == .active { model.becameActive() } else { model.becameInactive() }
                }
        }
    }
}
