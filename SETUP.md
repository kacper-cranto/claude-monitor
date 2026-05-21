# Setup

Step-by-step for building Claude Monitor on your own Apple Developer account.

## Prerequisites

- **Xcode 16+** (uses Xcode 16's `PBXFileSystemSynchronizedRootGroup` — older Xcode won't open the project cleanly)
- **Apple Developer account**:
  - **Free Personal Team** — works for local install on your own devices, but builds expire after 7 days and you can't use App Groups (which the widget and watch complications need to share data)
  - **Paid ($99/year)** — required for App Groups, TestFlight, and 1-year provisioning
- **A real Apple Watch** or paired Watch Simulator — to test watchOS targets

## 1. Clone

```bash
git clone https://github.com/<your-fork>/claude-monitor.git
cd claude-monitor
open ClaudeMonitor/ClaudeMonitor.xcodeproj
```

## 2. Change identifiers to your own

The codebase ships with placeholder identifiers (`com.example.ClaudeMonitor*` and `group.com.example.claudemonitor`). You must replace them with your own — Apple won't let two developers use the same bundle ID.

**Pick your own prefix** (e.g., `com.yourname.ClaudeMonitor`). Then do a project-wide find/replace:

| Find | Replace with |
|------|--------------|
| `com.example.ClaudeMonitor` | `com.yourname.ClaudeMonitor` |
| `group.com.example.claudemonitor` | `group.com.yourname.claudemonitor` |

Files touched: `project.pbxproj`, all `*.entitlements`, `Info.plist`, and a handful of Swift constants in `BackgroundRefreshManager.swift`, `SnapshotStore.swift`, `WatchSnapshotReceiver.swift`, `ClaudeMonitorWidget.swift`, `ClaudeMonitorWatchWidget.swift`.

Quick command (macOS/Linux):

```bash
grep -rl "com\.example" --include="*.swift" --include="*.plist" --include="*.entitlements" --include="*.pbxproj" \
  | xargs sed -i '' 's/com\.example/com.yourname/g'
```

## 3. Set your Development Team in Xcode

Open the project, select the **ClaudeMonitor** target → **Signing & Capabilities** → set **Team** to your Apple Developer team.

Repeat for the other three targets:
- `ClaudeMonitorWidgetExtension`
- `ClaudeMonitorWatch Watch App`
- `ClaudeMonitorWatchWidgetExtension`

Xcode will auto-generate provisioning profiles. If it complains about missing capabilities — that's expected; continue to step 4.

## 4. Register App Group in Apple Developer Portal

For paired widget + watch data sharing.

1. Go to https://developer.apple.com/account/resources/identifiers/list
2. Switch to **App Groups** filter (top of list)
3. **+** → create new → identifier: `group.com.yourname.claudemonitor` → save

Then re-add the App Group capability to each of the four targets in Xcode (Signing & Capabilities → **+ Capability** → **App Groups** → check the group you just registered). Xcode usually auto-discovers it; if not, click the **+** under the App Groups list and enter the identifier manually.

## 5. Background refresh capability

Only for the main `ClaudeMonitor` target:

1. **Signing & Capabilities** → **+ Capability** → **Background Modes** → check **Background fetch**
2. Open the **Info** tab → add key `Permitted background task scheduler identifiers` (`BGTaskSchedulerPermittedIdentifiers`) as an array → add one string: `com.yourname.ClaudeMonitor.refresh` (must match the value in `BackgroundRefreshManager.swift`, which you already replaced in step 2)

## 6. Build & run

- Connect your iPhone via USB (enable Developer Mode in Settings → Privacy & Security if first time)
- Select **ClaudeMonitor** scheme + your iPhone as destination → `Cmd-R`
- Log in to claude.ai in the WebView when prompted
- Verify main app shows your session/weekly metrics

For widget: long-press home screen → **+** → search "Claude" → add. For watch complication: long-press watch face → Edit → swap a complication slot → look for "Claude".

## Troubleshooting

**App icon missing errors at TestFlight upload** — `AppIcon.png` is included in `Assets.xcassets/AppIcon.appiconset/` (single 1024×1024 source, Xcode auto-generates the rest). Replace with your own design if you want.

**Widget shows "Open app to log in" even after login** — App Group entitlement not properly configured. Verify step 4.

**Watch complication doesn't appear in picker** — make sure deployment targets match (the project uses `WATCHOS_DEPLOYMENT_TARGET = 11.6` so your watch needs at least that). Verify the Watch Widget Extension is embedded in the Watch App (Embed Foundation Extensions phase). After install, open the Watch app once to trigger `WCSession` activation, then restart the watch and re-check.

**iOS background refresh not firing** — iOS heavily throttles `BGAppRefreshTask`. The `Refresh interval` in app settings is a hint, not a guarantee. You can simulate it manually: in Xcode while debugging, Debug menu → Simulate Background App Refresh.

## What this app does NOT do

- It does not have a server. Cookies and snapshot live only on your device.
- It does not use any official Anthropic API — it hits the same internal endpoint your browser uses on `claude.ai/settings/usage`. This endpoint may change or break at any time. See README for the full disclaimer.
- It does not publish to the App Store. This is intentional (see disclaimer).
