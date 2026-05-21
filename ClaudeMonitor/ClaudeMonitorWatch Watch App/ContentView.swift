import SwiftUI

struct ContentView: View {
    @State private var receiver = WatchSnapshotReceiver.shared

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                if let snapshot = receiver.snapshot {
                    MetricRow(
                        title: "Session",
                        utilization: snapshot.response.fiveHour.utilization,
                        resetsAt: snapshot.response.fiveHour.resetsAt
                    )
                    MetricRow(
                        title: "Weekly",
                        utilization: snapshot.response.sevenDay.utilization,
                        resetsAt: snapshot.response.sevenDay.resetsAt
                    )

                    Text("Updated \(snapshot.fetchedAt, format: .relative(presentation: .named))")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                } else {
                    waitingState
                }

                Button(action: { receiver.requestRefresh() }) {
                    Label("Refresh", systemImage: "arrow.clockwise")
                        .font(.caption)
                }
                .buttonStyle(.bordered)
                .padding(.top, 4)
            }
            .padding(.horizontal, 4)
        }
    }

    private var waitingState: some View {
        VStack(spacing: 8) {
            Image(systemName: "applewatch.radiowaves.left.and.right")
                .font(.title2)
                .foregroundStyle(.secondary)
            Text("Waiting for iPhone")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text("Open Claude Monitor on iPhone")
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
        }
        .padding(.vertical, 20)
    }
}

// MARK: - Metric row

private struct MetricRow: View {
    let title: String
    let utilization: Double
    let resetsAt: Date?

    private var color: Color {
        switch utilization {
        case ..<50: return .green
        case ..<80: return .yellow
        default: return .red
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)

            HStack(alignment: .lastTextBaseline, spacing: 1) {
                Text("\(Int(utilization.rounded()))")
                    .font(.system(size: 32, weight: .heavy, design: .rounded))
                    .foregroundStyle(color)
                    .contentTransition(.numericText())
                Text("%")
                    .font(.system(size: 16, weight: .heavy, design: .rounded))
                    .foregroundStyle(color)
                Spacer()
            }

            ProgressView(value: min(max(utilization, 0), 100), total: 100)
                .tint(color)

            if let resetsAt {
                TimelineView(.periodic(from: .now, by: 60)) { context in
                    Text(resetText(resetsAt: resetsAt, now: context.date))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 4)
    }

    private static let countdownFormatter: DateComponentsFormatter = {
        let f = DateComponentsFormatter()
        f.allowedUnits = [.hour, .minute]
        f.unitsStyle = .abbreviated
        f.zeroFormattingBehavior = .dropLeading
        return f
    }()

    private func resetText(resetsAt: Date, now: Date) -> String {
        let interval = resetsAt.timeIntervalSince(now)
        guard interval > 0 else { return "Resetting now" }
        if interval < 60 { return "Resets <1m" }
        let str = Self.countdownFormatter.string(from: interval) ?? "soon"
        return "Resets in \(str)"
    }
}
