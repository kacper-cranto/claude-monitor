import SwiftUI

struct SettingsView: View {
    @State private var settings = SettingsStore.shared

    private var intervalBinding: Binding<Double> {
        Binding(
            get: { Double(settings.refreshIntervalMinutes) },
            set: { settings.refreshIntervalMinutes = Int($0.rounded()) }
        )
    }

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Refresh every")
                        Spacer()
                        Text("\(settings.refreshIntervalMinutes) min")
                            .font(.body.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }

                    Slider(
                        value: intervalBinding,
                        in: Double(SettingsStore.minIntervalMinutes)...Double(SettingsStore.maxIntervalMinutes),
                        step: 1
                    ) {
                        Text("Interval")
                    } minimumValueLabel: {
                        Text("1m").font(.caption2)
                    } maximumValueLabel: {
                        Text("60m").font(.caption2)
                    }
                }
                .padding(.vertical, 4)
            } header: {
                Text("Refresh")
            } footer: {
                Text("How often the app polls claude.ai when active in foreground. Background refresh uses the same interval as a hint, but iOS may throttle to longer (typically 15+ min).")
            }
        }
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    NavigationStack {
        SettingsView()
    }
}
