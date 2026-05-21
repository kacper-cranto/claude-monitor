import SwiftUI

@main
struct ClaudeMonitorWatchApp: App {
    init() {
        WatchSnapshotReceiver.shared.activate()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
