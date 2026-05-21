import Foundation
import WatchConnectivity

/// Push'uje snapshot z iPhone'a do sparowanego Apple Watcha przez WatchConnectivity.
///
/// Używa `updateApplicationContext` zamiast `transferUserInfo` bo:
/// - replace-on-write (Watch zawsze ma najświeższe dane, nie kolejkuje starych)
/// - delivered ASAP gdy Watch jest reachable, w tle gdy nie
/// - survival między restartami sesji
///
/// Watch counterpart aktywuje swoją `WCSession` i implementuje
/// `session(_:didReceiveApplicationContext:)` żeby odebrać payload.
final class WatchSyncService: NSObject {
    static let shared = WatchSyncService()

    private let payloadKey = "snapshot_v1"

    func activate() {
        guard WCSession.isSupported() else {
            print("[WatchSync] WCSession not supported on this device")
            return
        }
        let session = WCSession.default
        session.delegate = self
        session.activate()
    }

    func send(_ response: UsageResponse, fetchedAt: Date) {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated else {
            print("[WatchSync] Session not activated yet – skipping push")
            return
        }
        guard session.isPaired else {
            print("[WatchSync] No paired Watch")
            return
        }
        guard session.isWatchAppInstalled else {
            print("[WatchSync] Watch app not installed")
            return
        }

        let stored = SnapshotStore.StoredSnapshot(response: response, fetchedAt: fetchedAt)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601

        do {
            let data = try encoder.encode(stored)
            try session.updateApplicationContext([payloadKey: data])
            print("[WatchSync] Pushed \(data.count)B snapshot to Watch")
        } catch {
            print("[WatchSync] Push failed: \(error)")
        }
    }
}

// MARK: - WCSessionDelegate

extension WatchSyncService: WCSessionDelegate {
    nonisolated func session(_ session: WCSession,
                             activationDidCompleteWith activationState: WCSessionActivationState,
                             error: Error?) {
        if let error {
            print("[WatchSync] Activation error: \(error)")
            return
        }
        print("[WatchSync] Activated (state=\(activationState.rawValue), paired=\(session.isPaired), installed=\(session.isWatchAppInstalled))")
    }

    // iOS-only: wymagane przez protokół na iOS, na watchOS te metody nie istnieją.
    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {
        print("[WatchSync] Session inactive")
    }

    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        print("[WatchSync] Session deactivated – reactivating")
        WCSession.default.activate()
    }

    // Watch może poprosić iPhone o force refresh przez tap przycisku Refresh na zegarku.
    nonisolated func session(_ session: WCSession,
                             didReceiveMessage message: [String: Any],
                             replyHandler: @escaping ([String: Any]) -> Void) {
        if message["request"] as? String == "refresh" {
            print("[WatchSync] Watch requested refresh")
            replyHandler(["ack": true])
            Task { @MainActor in
                await UsageStore.shared.refresh()
                // refresh() w środku sam wywoła `WatchSyncService.send(...)` po sukcesie –
                // Watch dostanie świeży snapshot tym samym kanałem applicationContext.
            }
        } else {
            replyHandler([:])
        }
    }
}
