import SwiftUI

@main
struct ClaudeMonitorApp: App {
    @Environment(\.scenePhase) private var scenePhase

    init() {
        // MUSI być wywołane synchroniczne przed zakończeniem application launch –
        // BGTaskScheduler.register fail jeśli zostanie zarejestrowane później.
        BackgroundRefreshManager.registerHandler(store: UsageStore.shared)
        WatchSyncService.shared.activate()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .background {
                BackgroundRefreshManager.scheduleNext()
            }
        }
    }
}
