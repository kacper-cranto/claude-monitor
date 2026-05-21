import WidgetKit
import SwiftUI

// MARK: - Family dispatcher

struct WatchComplicationView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ComplicationEntry

    var body: some View {
        switch family {
        case .accessoryCorner: CornerView(entry: entry)
        case .accessoryCircular: CircularView(entry: entry)
        case .accessoryRectangular: RectangularView(entry: entry)
        case .accessoryInline: InlineView(entry: entry)
        default: CircularView(entry: entry)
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

private func countdownText(resetsAt: Date?, now: Date) -> String {
    guard let resetsAt else { return "—" }
    let interval = resetsAt.timeIntervalSince(now)
    guard interval > 0 else { return "now" }
    if interval < 60 { return "<1m" }
    return countdownFormatter.string(from: interval) ?? "soon"
}

// MARK: - accessoryCorner

struct CornerView: View {
    let entry: ComplicationEntry

    var body: some View {
        if let util = entry.utilization {
            Gauge(value: min(max(util, 0), 100), in: 0...100) {
                EmptyView()
            } currentValueLabel: {
                Text("\(Int(util.rounded()))")
            }
            .gaugeStyle(.accessoryCircular)
            .tint(tintColor(for: util))
            .widgetLabel("Claude")
        } else {
            Image(systemName: "lock")
                .widgetLabel("No data")
        }
    }
}

// MARK: - accessoryCircular

struct CircularView: View {
    let entry: ComplicationEntry

    var body: some View {
        if let util = entry.utilization {
            Gauge(value: min(max(util, 0), 100), in: 0...100) {
                Text("%")
                    .font(.caption2)
            } currentValueLabel: {
                Text("\(Int(util.rounded()))")
                    .font(.system(size: 18, weight: .bold, design: .rounded))
            }
            .gaugeStyle(.accessoryCircular)
            .tint(tintColor(for: util))
        } else {
            Image(systemName: "lock")
        }
    }
}

// MARK: - accessoryRectangular

struct RectangularView: View {
    let entry: ComplicationEntry

    var body: some View {
        if let util = entry.utilization {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 3) {
                    Image(systemName: "hourglass")
                        .font(.caption2)
                    Text("Claude · \(Int(util.rounded()))%")
                        .font(.headline)
                }
                ProgressView(value: min(max(util, 0), 100), total: 100)
                Text("Resets in \(countdownText(resetsAt: entry.resetsAt, now: entry.date))")
                    .font(.caption2)
            }
            .widgetAccentable()
        } else {
            HStack {
                Image(systemName: "lock")
                Text("Open app")
            }
        }
    }
}

// MARK: - accessoryInline

struct InlineView: View {
    let entry: ComplicationEntry

    var body: some View {
        if let util = entry.utilization {
            Text("Claude \(Int(util.rounded()))% · \(countdownText(resetsAt: entry.resetsAt, now: entry.date))")
        } else {
            Text("Claude · no data")
        }
    }
}
