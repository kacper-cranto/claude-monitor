import Foundation
import Observation
import WatchConnectivity
import WidgetKit

/// Snapshot dostarczony z iPhone'a przez WatchConnectivity. Lekki mirror struktur
/// z main appki (tylko `five_hour` + `seven_day`, reszta pól usage jest ignorowana).
struct WatchSnapshotData: Codable {
    let response: Response
    let fetchedAt: Date

    struct Response: Codable {
        let fiveHour: Window
        let sevenDay: Window

        enum CodingKeys: String, CodingKey {
            case fiveHour = "five_hour"
            case sevenDay = "seven_day"
        }
    }

    struct Window: Codable {
        let utilization: Double
        let resetsAt: Date?

        enum CodingKeys: String, CodingKey {
            case utilization
            case resetsAt = "resets_at"
        }
    }
}

/// Wspólne miejsce zapisu/odczytu snapshotu na zegarku. Watch app pisze tu po WC ingest,
/// Watch widget extension (complications) czyta. Wymaga App Group entitlement na obu Watch
/// targetach. Fallback do UserDefaults, gdy entitlement niedostępne – wtedy widget nic nie zobaczy.
enum WatchSnapshotStorage {
    // Musi być ten sam ID co w iOS – App Group container jest per-platforma per-device,
    // więc dane się nie mieszają.
    static let appGroupID = "group.com.example.claudemonitor"
    static let fileName = "watch_snapshot_v1.json"
    static let legacyDefaultsKey = "watch_snapshot_v1"

    static var fileURL: URL? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: appGroupID)?
            .appendingPathComponent(fileName)
    }

    static func write(_ data: Data) {
        if let url = fileURL {
            try? data.write(to: url, options: .atomic)
        } else {
            // Fallback – widget extension nie zobaczy, ale main app dalej działa.
            UserDefaults.standard.set(data, forKey: legacyDefaultsKey)
        }
    }

    static func read() -> Data? {
        if let url = fileURL,
           FileManager.default.fileExists(atPath: url.path),
           let data = try? Data(contentsOf: url) {
            return data
        }
        return UserDefaults.standard.data(forKey: legacyDefaultsKey)
    }

    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()
}

/// Singleton `@Observable` po stronie zegarka – odbiera snapshot z iPhone'a,
/// hydratuje z shared storage przy starcie, pozwala UI re-renderować przy zmianie.
@Observable
final class WatchSnapshotReceiver: NSObject {
    static let shared = WatchSnapshotReceiver()

    private(set) var snapshot: WatchSnapshotData?
    private(set) var lastError: String?

    private static let payloadKey = "snapshot_v1"

    override init() {
        super.init()
        if let data = WatchSnapshotStorage.read(),
           let cached = try? WatchSnapshotStorage.decoder.decode(WatchSnapshotData.self, from: data) {
            self.snapshot = cached
        }
    }

    func activate() {
        guard WCSession.isSupported() else {
            print("[WatchReceiver] WCSession not supported")
            return
        }
        let session = WCSession.default
        session.delegate = self
        session.activate()
    }

    func requestRefresh() {
        let session = WCSession.default
        guard session.activationState == .activated else {
            print("[WatchReceiver] Cannot refresh – session not activated")
            return
        }
        guard session.isReachable else {
            print("[WatchReceiver] Cannot refresh – iPhone not reachable")
            return
        }
        session.sendMessage(["request": "refresh"], replyHandler: nil) { error in
            print("[WatchReceiver] sendMessage failed: \(error)")
        }
    }

    @MainActor
    fileprivate func ingest(_ data: Data) {
        do {
            let decoded = try WatchSnapshotStorage.decoder.decode(WatchSnapshotData.self, from: data)
            self.snapshot = decoded
            self.lastError = nil
            WatchSnapshotStorage.write(data)
            print("[WatchReceiver] Snapshot ingested (fetchedAt=\(decoded.fetchedAt))")
            // Wymuś complication timeline reload – inaczej cienie sterczą do końca polityki .after.
            WidgetCenter.shared.reloadAllTimelines()
        } catch {
            self.lastError = String(describing: error)
            print("[WatchReceiver] Decode failed: \(error)")
        }
    }
}

// MARK: - WCSessionDelegate

extension WatchSnapshotReceiver: WCSessionDelegate {
    nonisolated func session(_ session: WCSession,
                             activationDidCompleteWith activationState: WCSessionActivationState,
                             error: Error?) {
        if let error {
            print("[WatchReceiver] Activation error: \(error)")
            return
        }
        print("[WatchReceiver] Activated (state=\(activationState.rawValue), reachable=\(session.isReachable))")
    }

    nonisolated func session(_ session: WCSession,
                             didReceiveApplicationContext applicationContext: [String: Any]) {
        guard let data = applicationContext[WatchSnapshotReceiver.payloadKey] as? Data else {
            print("[WatchReceiver] applicationContext without payload key")
            return
        }
        Task { @MainActor in
            WatchSnapshotReceiver.shared.ingest(data)
        }
    }
}
