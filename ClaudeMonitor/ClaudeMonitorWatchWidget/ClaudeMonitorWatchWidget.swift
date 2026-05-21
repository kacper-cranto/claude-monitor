import WidgetKit
import SwiftUI

// MARK: - Widget configuration

struct ClaudeMonitorWatchWidget: Widget {
    let kind: String = "ClaudeMonitorWatchWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: WatchComplicationProvider()) { entry in
            WatchComplicationView(entry: entry)
        }
        .configurationDisplayName("Claude")
        .description("Current 5-hour session utilization.")
        .supportedFamilies([
            .accessoryCorner,
            .accessoryCircular,
            .accessoryRectangular,
            .accessoryInline
        ])
    }
}

// MARK: - Timeline entry

struct ComplicationEntry: TimelineEntry {
    let date: Date
    let utilization: Double?
    let resetsAt: Date?
    let fetchedAt: Date?

    static let placeholder = ComplicationEntry(
        date: .now,
        utilization: 42,
        resetsAt: .now.addingTimeInterval(2 * 3600 + 17 * 60),
        fetchedAt: .now
    )
}

// MARK: - Timeline provider

struct WatchComplicationProvider: TimelineProvider {
    // Musi zgadzać się z App Group skonfigurowanym na obu Watch targetach
    // (Watch App i Watch Widget Extension).
    private let appGroupID = "group.com.example.claudemonitor"
    private let fileName = "watch_snapshot_v1.json"

    func placeholder(in context: Context) -> ComplicationEntry {
        .placeholder
    }

    func getSnapshot(in context: Context, completion: @escaping (ComplicationEntry) -> Void) {
        completion(loadEntry(at: .now))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ComplicationEntry>) -> Void) {
        let now = Date()
        let entries: [ComplicationEntry] = (0..<4).map { i in
            loadEntry(at: now.addingTimeInterval(TimeInterval(i * 15 * 60)))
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

            enum CodingKeys: String, CodingKey {
                case fiveHour = "five_hour"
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

    private func loadEntry(at date: Date) -> ComplicationEntry {
        guard let url = FileManager.default
                .containerURL(forSecurityApplicationGroupIdentifier: appGroupID)?
                .appendingPathComponent(fileName),
              FileManager.default.fileExists(atPath: url.path),
              let data = try? Data(contentsOf: url) else {
            return ComplicationEntry(date: date, utilization: nil, resetsAt: nil, fetchedAt: nil)
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        guard let stored = try? decoder.decode(StoredJSON.self, from: data) else {
            return ComplicationEntry(date: date, utilization: nil, resetsAt: nil, fetchedAt: nil)
        }

        return ComplicationEntry(
            date: date,
            utilization: stored.response.fiveHour.utilization,
            resetsAt: stored.response.fiveHour.resetsAt,
            fetchedAt: stored.fetchedAt
        )
    }
}
