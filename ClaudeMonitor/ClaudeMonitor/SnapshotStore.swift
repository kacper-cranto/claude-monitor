import Foundation
import WidgetKit

/// Persistuje ostatni snapshot usage do App Group shared container, żeby widget (M4)
/// i watchOS app (M5) mogły go czytać bez własnego networkingu.
///
/// Fallback: gdy App Group entitlement nie jest jeszcze ustawiony w Xcode
/// (`containerURL(...)` == nil), zapis idzie do Documents directory main app.
/// Apka działa, ale widget/watch nic nie zobaczy dopóki capability nie zostanie dodany.
final class SnapshotStore {
    static let shared = SnapshotStore()
    // Musi się zgadzać z App Group dodanym w Xcode → Signing & Capabilities (oba targety).
    static let appGroupID = "group.com.example.claudemonitor"

    struct StoredSnapshot: Codable {
        let response: UsageResponse
        let fetchedAt: Date
    }

    private let fileName = "usage_snapshot_v1.json"

    private var fileURL: URL? {
        let fm = FileManager.default
        if let group = fm.containerURL(forSecurityApplicationGroupIdentifier: Self.appGroupID) {
            return group.appendingPathComponent(fileName)
        }
        // Fallback: main app's Documents directory.
        return fm.urls(for: .documentDirectory, in: .userDomainMask)
            .first?
            .appendingPathComponent(fileName)
    }

    private var isUsingAppGroup: Bool {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: Self.appGroupID) != nil
    }

    func save(_ response: UsageResponse, fetchedAt: Date = Date()) {
        guard let url = fileURL else {
            print("[SnapshotStore] No writable location – skipping save")
            return
        }
        let stored = StoredSnapshot(response: response, fetchedAt: fetchedAt)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        do {
            let data = try encoder.encode(stored)
            try data.write(to: url, options: .atomic)
            let location = isUsingAppGroup ? "App Group" : "Documents (fallback)"
            print("[SnapshotStore] Saved snapshot → \(location)")
            // Wymuś re-odczyt z dysku przez widget – inaczej czekałby do końca polityki .after(15min).
            WidgetCenter.shared.reloadAllTimelines()
        } catch {
            print("[SnapshotStore] Save failed: \(error)")
        }
    }

    func load() -> StoredSnapshot? {
        guard let url = fileURL,
              FileManager.default.fileExists(atPath: url.path) else {
            return nil
        }
        do {
            let data = try Data(contentsOf: url)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return try decoder.decode(StoredSnapshot.self, from: data)
        } catch {
            print("[SnapshotStore] Load failed: \(error)")
            return nil
        }
    }

    func clear() {
        guard let url = fileURL else { return }
        try? FileManager.default.removeItem(at: url)
    }
}
