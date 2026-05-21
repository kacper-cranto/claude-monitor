import WidgetKit
import SwiftUI

// MARK: - Family dispatcher

struct ClaudeMonitorWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SnapshotEntry

    var body: some View {
        switch family {
        case .systemSmall: SmallView(entry: entry)
        case .systemMedium: MediumView(entry: entry)
        case .accessoryRectangular: RectangularView(entry: entry)
        case .accessoryCircular: CircularView(entry: entry)
        default: SmallView(entry: entry)
        }
    }
}

// MARK: - Shared helpers

private func tintColor(for utilization: Double) -> Color {
    switch utilization {
    case ..<50: return .green
    case ..<80: return .yellow
    default: return .red
    }
}

private let countdownFormatter: DateComponentsFormatter = {
    let f = DateComponentsFormatter()
    f.allowedUnits = [.hour, .minute]
    f.unitsStyle = .abbreviated
    f.zeroFormattingBehavior = .dropLeading
    return f
}()

private func resetText(resetsAt: Date?, now: Date) -> String {
    guard let resetsAt else { return "—" }
    let interval = resetsAt.timeIntervalSince(now)
    guard interval > 0 else { return "now" }
    if interval < 60 { return "<1m" }
    return countdownFormatter.string(from: interval) ?? "soon"
}

private struct EmptyStateView: View {
    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: "lock")
                .font(.title2)
                .foregroundStyle(.secondary)
            Text("Open app to log in")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - systemSmall

struct SmallView: View {
    let entry: SnapshotEntry

    var body: some View {
        if let util = entry.fiveHourUtilization {
            VStack(alignment: .leading, spacing: 4) {
                Text("Session")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)

                HStack(alignment: .lastTextBaseline, spacing: 1) {
                    Text("\(Int(util.rounded()))")
                        .font(.system(size: 48, weight: .heavy, design: .rounded))
                        .foregroundStyle(tintColor(for: util))
                    Text("%")
                        .font(.system(size: 22, weight: .heavy, design: .rounded))
                        .foregroundStyle(tintColor(for: util))
                }

                ProgressView(value: min(max(util, 0), 100), total: 100)
                    .tint(tintColor(for: util))

                Text("Resets in \(resetText(resetsAt: entry.fiveHourResetsAt, now: entry.date))")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else {
            EmptyStateView()
        }
    }
}

// MARK: - systemMedium

struct MediumView: View {
    let entry: SnapshotEntry

    var body: some View {
        if let fiveHour = entry.fiveHourUtilization, let weekly = entry.sevenDayUtilization {
            HStack(spacing: 16) {
                metric(
                    title: "Session",
                    util: fiveHour,
                    resetsAt: entry.fiveHourResetsAt
                )
                Divider()
                metric(
                    title: "Weekly",
                    util: weekly,
                    resetsAt: entry.sevenDayResetsAt
                )
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            SmallView(entry: entry)
        }
    }

    private func metric(title: String, util: Double, resetsAt: Date?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)

            HStack(alignment: .lastTextBaseline, spacing: 1) {
                Text("\(Int(util.rounded()))")
                    .font(.system(size: 36, weight: .heavy, design: .rounded))
                    .foregroundStyle(tintColor(for: util))
                Text("%")
                    .font(.system(size: 18, weight: .heavy, design: .rounded))
                    .foregroundStyle(tintColor(for: util))
            }

            ProgressView(value: min(max(util, 0), 100), total: 100)
                .tint(tintColor(for: util))

            Text("Resets in \(resetText(resetsAt: resetsAt, now: entry.date))")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}

// MARK: - accessoryRectangular (Lock Screen)

struct RectangularView: View {
    let entry: SnapshotEntry

    var body: some View {
        if let util = entry.fiveHourUtilization {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Image(systemName: "hourglass")
                        .font(.caption2)
                    Text("Claude · \(Int(util.rounded()))%")
                        .font(.headline)
                }
                ProgressView(value: min(max(util, 0), 100), total: 100)
                Text("Resets in \(resetText(resetsAt: entry.fiveHourResetsAt, now: entry.date))")
                    .font(.caption2)
            }
            .widgetAccentable()
        } else {
            HStack(spacing: 4) {
                Image(systemName: "lock")
                Text("Open app")
            }
        }
    }
}

// MARK: - accessoryCircular (Lock Screen)

struct CircularView: View {
    let entry: SnapshotEntry

    var body: some View {
        if let util = entry.fiveHourUtilization {
            Gauge(value: min(max(util, 0), 100), in: 0...100) {
                Text("%")
            } currentValueLabel: {
                Text("\(Int(util.rounded()))")
            }
            .gaugeStyle(.accessoryCircularCapacity)
        } else {
            Image(systemName: "lock")
        }
    }
}
