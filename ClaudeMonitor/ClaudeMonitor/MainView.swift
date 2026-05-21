import SwiftUI

/// Główny widok 4 metryk (session + weekly). Zarządza pollingiem co 60s przez `.task(id:)`
/// powiązany ze `scenePhase` – task jest cancellowany automatycznie, gdy apka idzie w tło.
struct MainView: View {
    @Bindable var store: UsageStore
    let onRequestAuth: () -> Void

    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            if !store.hasCookies && !store.needsReauth {
                emptyState
            } else {
                content
            }
        }
        .task(id: scenePhase) {
            await runActivePolling()
        }
    }

    // MARK: - Empty state

    private var emptyState: some View {
        VStack(spacing: 20) {
            Image(systemName: "chart.line.uptrend.xyaxis")
                .font(.system(size: 64))
                .foregroundStyle(.tertiary)
            Text("Log in to start")
                .font(.title2.bold())
            Text("Connect your claude.ai account to track your subscription usage limits.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
            Button(action: onRequestAuth) {
                Label("Login via claude.ai", systemImage: "person.crop.circle.badge.checkmark")
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }

    // MARK: - Loaded content

    private var content: some View {
        ScrollView {
            VStack(spacing: 16) {
                if store.needsReauth {
                    Banner(
                        text: "Session expired – tap to re-login",
                        icon: "lock.rotation",
                        tint: .orange,
                        action: onRequestAuth
                    )
                } else if let err = store.error {
                    Banner(
                        text: text(for: err),
                        icon: "exclamationmark.triangle.fill",
                        tint: .red,
                        action: nil
                    )
                }

                if let snapshot = store.snapshot {
                    MetricCard(
                        title: "Current Session",
                        subtitle: "5-hour window",
                        utilization: snapshot.fiveHour.utilization,
                        resetsAt: snapshot.fiveHour.resetsAt
                    )
                    MetricCard(
                        title: "Weekly Usage",
                        subtitle: "7-day window, all models",
                        utilization: snapshot.sevenDay.utilization,
                        resetsAt: snapshot.sevenDay.resetsAt
                    )
                } else if store.isLoading {
                    ProgressView()
                        .padding(.top, 60)
                }

                if let lastUpdated = store.lastUpdated {
                    Text("Updated \(lastUpdated, format: .relative(presentation: .named))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.top, 4)
                }
            }
            .padding()
        }
        .refreshable {
            await store.refresh()
        }
    }

    // MARK: - Polling

    private func runActivePolling() async {
        guard scenePhase == .active else { return }
        await store.refresh()
        while !Task.isCancelled {
            // Czyta setting na każdą iterację – user może zmienić w Settings i kolejny
            // sleep już użyje nowej wartości (bez restartu task).
            let seconds = SettingsStore.shared.refreshIntervalMinutes * 60
            do {
                try await Task.sleep(for: .seconds(seconds))
            } catch {
                return
            }
            if Task.isCancelled { return }
            await store.refresh()
        }
    }

    private func text(for kind: UsageStore.ErrorKind) -> String {
        switch kind {
        case .network: return "Connection error – pull to retry"
        case .decoding: return "Could not parse response – try refreshing"
        case .other(let msg): return msg
        }
    }
}

// MARK: - Banner

private struct Banner: View {
    let text: String
    let icon: String
    let tint: Color
    let action: (() -> Void)?

    var body: some View {
        let row = HStack(spacing: 12) {
            Image(systemName: icon)
            Text(text)
                .multilineTextAlignment(.leading)
            Spacer(minLength: 8)
            if action != nil {
                Image(systemName: "chevron.right")
                    .font(.caption.bold())
                    .opacity(0.8)
            }
        }
        .font(.callout)
        .foregroundStyle(.white)
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint.gradient, in: RoundedRectangle(cornerRadius: 12))

        if let action {
            Button(action: action) { row }
                .buttonStyle(.plain)
        } else {
            row
        }
    }
}

// MARK: - MetricCard

private struct MetricCard: View {
    let title: String
    let subtitle: String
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
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack(alignment: .lastTextBaseline, spacing: 2) {
                Text("\(Int(utilization.rounded()))")
                    .font(.system(size: 64, weight: .heavy, design: .rounded))
                    .foregroundStyle(color)
                    .contentTransition(.numericText())
                Text("%")
                    .font(.system(size: 28, weight: .heavy, design: .rounded))
                    .foregroundStyle(color)
                Spacer()
            }

            ProgressView(value: min(max(utilization, 0), 100), total: 100)
                .tint(color)

            if let resetsAt {
                TimelineView(.periodic(from: .now, by: 30)) { context in
                    Text(resetText(resetsAt: resetsAt, now: context.date))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
    }

    private static let countdownFormatter: DateComponentsFormatter = {
        let f = DateComponentsFormatter()
        f.allowedUnits = [.hour, .minute]
        f.unitsStyle = .abbreviated
        f.zeroFormattingBehavior = .dropLeading
        return f
    }()

    private static let absoluteFormat = Date.FormatStyle()
        .weekday(.abbreviated)
        .hour(.defaultDigits(amPM: .abbreviated))
        .minute()

    private func resetText(resetsAt: Date, now: Date) -> String {
        let interval = resetsAt.timeIntervalSince(now)
        guard interval > 0 else { return "Resetting now…" }

        if interval < 24 * 3600 {
            // Pod minutą formatter zwraca pusty string – wymuszamy "<1m"
            if interval < 60 { return "Resets in <1m" }
            let str = Self.countdownFormatter.string(from: interval) ?? "soon"
            return "Resets in \(str)"
        } else {
            return "Resets \(resetsAt.formatted(Self.absoluteFormat))"
        }
    }
}
