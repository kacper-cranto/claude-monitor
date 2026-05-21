import Foundation
import BackgroundTasks

/// `BGAppRefreshTask` scheduling i handling. iOS finalnie decyduje kiedy odpalić
/// (zwykle nie częściej niż ~15-60 min, niezależnie od `earliestBeginDate`).
/// Nasze `refreshIntervalMinutes` z SettingsStore jest *hintem*, nie gwarancją.
///
/// Lifecycle:
/// 1. App.init() → register handler (synchroniczne, przed scene setup – obligatory)
/// 2. App entering background → `scheduleNext()`
/// 3. Po sukcesie w handlerze → `scheduleNext()` ponownie
enum BackgroundRefreshManager {
    // Musi się zgadzać z wpisem w Info.plist → BGTaskSchedulerPermittedIdentifiers.
    static let taskIdentifier = "com.example.ClaudeMonitor.refresh"

    /// Rejestruje handler – MUSI być wywołane przed `application(_:didFinishLaunchingWithOptions:)`
    /// zakończeniem, w praktyce z `App.init()`.
    static func registerHandler(store: UsageStore) {
        BGTaskScheduler.shared.register(
            forTaskWithIdentifier: taskIdentifier,
            using: nil  // main queue
        ) { task in
            guard let refreshTask = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            handle(task: refreshTask, store: store)
        }
        print("[BGRefresh] Handler registered for \(taskIdentifier)")
    }

    /// Schedule next refresh. Wywoływane gdy apka wchodzi w tło i po każdym
    /// udanym backgroundzie. Jeśli już jest zaplanowane – BGTaskScheduler zignoruje.
    static func scheduleNext() {
        let interval = SettingsStore.shared.refreshIntervalMinutes * 60
        let request = BGAppRefreshTaskRequest(identifier: taskIdentifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: TimeInterval(interval))
        do {
            try BGTaskScheduler.shared.submit(request)
            print("[BGRefresh] Scheduled next refresh in \(interval)s (\(interval/60) min)")
        } catch {
            print("[BGRefresh] Schedule failed: \(error)")
        }
    }

    // MARK: - Handler

    private static func handle(task: BGAppRefreshTask, store: UsageStore) {
        print("[BGRefresh] Task fired")
        // iOS daje ~30s. Cancel jeśli przekroczymy.
        let work = Task { @MainActor in
            await store.refresh()
        }
        task.expirationHandler = {
            print("[BGRefresh] Task expired – cancelling")
            work.cancel()
            task.setTaskCompleted(success: false)
        }
        Task { @MainActor in
            await work.value
            print("[BGRefresh] Task finished – rescheduling")
            scheduleNext()
            task.setTaskCompleted(success: true)
        }
    }
}
