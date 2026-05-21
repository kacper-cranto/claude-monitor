import WidgetKit
import SwiftUI

// MARK: - Widget configuration

struct ClaudeMonitorWidget: Widget {
    let kind: String = "ClaudeMonitorWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: SnapshotProvider()) { entry in
            ClaudeMonitorWidgetEntryView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Claude Usage")
        .description("Current session and weekly utilization.")
        .supportedFamilies([
            .systemSmall,
            .systemMedium,
            .accessoryRectangular,
            .accessoryCircular
        ])
    }
}

// MARK: - Timeline entry

struct SnapshotEntry: TimelineEntry {
    let date: Date
    let fiveHourUtilization: Double?
    let fiveHourResetsAt: Date?
    let sevenDayUtilization: Double?
    let sevenDayResetsAt: Date?
    let fetchedAt: Date?

    static let empty = SnapshotEntry(
        date: .now,
        fiveHourUtilization: nil,
        fiveHourResetsAt: nil,
        sevenDayUtilization: nil,
        sevenDayResetsAt: nil,
        fetchedAt: nil
    )

    static let preview = SnapshotEntry(
        date: .now,
        fiveHourUtilization: 42,
        fiveHourResetsAt: .now.addingTimeInterval(3 * 3600 + 17 * 60),
        sevenDayUtilization: 58,
        sevenDayResetsAt: .now.addingTimeInterval(86400 * 3),
        fetchedAt: .now
    )
}

// MARK: - Timeline provider

struct SnapshotProvider: TimelineProvider {
    // Musi się zgadzać z `SnapshotStore.appGroupID` w main app oraz App Group
    // dodanym w Xcode → Signing & Capabilities (oba targety).
    private let appGroupID = "group.com.example.claudemonitor"
    private let fileName = "usage_snapshot_v1.json"

    func placeholder(in context: Context) -> SnapshotEntry {
        .preview
    }

    func getSnapshot(in context: Context, completion: @escaping (SnapshotEntry) -> Void) {
        completion(loadEntry(date: .now))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SnapshotEntry>) -> Void) {
        let now = Date()
        // 4 wpisy × 15 min – sam countdown odświeża się co `now`, dane usage są kopią
        // z disk snapshotu (główna apka / background refresh w M6 odświeży plik).
        let entries: [SnapshotEntry] = (0..<4).map { i in
            loadEntry(date: now.addingTimeInterval(TimeInterval(i * 15 * 60)))
        }
        let reload = now.addingTimeInterval(15 * 60)
        completion(Timeline(entries: entries, policy: .after(reload)))
    }

    // MARK: Loading from App Group container

    private struct StoredJSON: Decodable {
        let response: Response
        let fetchedAt: Date

        struct Response: Decodable {
            let fiveHour: Window
            let sevenDay: Window

            enum CodingKeys: String, CodingKey {
                case fiveHour = "five_hour"
                case sevenDay = "seven_day"
            }
        }

        struct Window: Decodable {
            let utilization: Double
            let resetsAt: Date?

            enum CodingKeys: String, CodingKey {
                case utilization
                case resetsAt = "resets_at"
            }
        }
    }

    private func loadEntry(date: Date) -> SnapshotEntry {
        guard let url = FileManager.default
                .containerURL(forSecurityApplicationGroupIdentifier: appGroupID)?
                .appendingPathComponent(fileName),
              FileManager.default.fileExists(atPath: url.path),
              let data = try? Data(contentsOf: url) else {
            return SnapshotEntry(
                date: date, fiveHourUtilization: nil, fiveHourResetsAt: nil,
                sevenDayUtilization: nil, sevenDayResetsAt: nil, fetchedAt: nil
            )
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        guard let stored = try? decoder.decode(StoredJSON.self, from: data) else {
            return SnapshotEntry(
                date: date, fiveHourUtilization: nil, fiveHourResetsAt: nil,
                sevenDayUtilization: nil, sevenDayResetsAt: nil, fetchedAt: nil
            )
        }

        return SnapshotEntry(
            date: date,
            fiveHourUtilization: stored.response.fiveHour.utilization,
            fiveHourResetsAt: stored.response.fiveHour.resetsAt,
            sevenDayUtilization: stored.response.sevenDay.utilization,
            sevenDayResetsAt: stored.response.sevenDay.resetsAt,
            fetchedAt: stored.fetchedAt
        )
    }
}
