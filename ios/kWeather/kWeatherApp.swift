import SwiftUI

@main
struct KWeatherApp: App {
    @State private var model = AppModel(source: OpenMeteoSource())
    @Environment(\.scenePhase) private var phase
    private let sounds = SoundBox.shared        // gets ready while the app starts

    init() { Studio.warmUp() }

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environment(model)
                .onOpenURL { model.open($0) }
                .onChange(of: phase, initial: true) { _, now in
                    if now == .active { model.becameActive() } else { model.becameInactive() }
                }
        }
    }
}
