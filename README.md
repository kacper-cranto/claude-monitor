# Claude Monitor

> Native iOS + Apple Watch app that shows your Claude.ai Pro/Max subscription usage at a glance. Home Screen widget. Watch complication. No backend.

![Platform](https://img.shields.io/badge/platform-iOS%2017%20%7C%20watchOS%2010-blue)
![Swift](https://img.shields.io/badge/Swift-5.9-orange)
![License](https://img.shields.io/badge/license-MIT-green)
![Status](https://img.shields.io/badge/status-personal--use-yellow)

<!-- Screenshots go here -->
<p align="center">
  <img src="docs/screenshots/widget.png" width="200" alt="iOS widget" />
  <img src="docs/screenshots/watch.png" width="180" alt="Watch complication" />
  <img src="docs/screenshots/app.png" width="200" alt="Main view" />
</p>

## What it does

Claude Monitor shows you the four numbers you actually care about as a Claude Max subscriber:

- **Current 5-hour session** – how much you've used, and when it resets
- **7-day weekly window** – same, for the longer rolling cap

That's it. No graphs, no historical analytics, no notifications (yet). The point is to glance at your wrist or Home Screen and decide whether you can fire off one more big Claude Code task before the limit hits.

## Why this exists

Anthropic doesn't publish an official API endpoint for these subscription-level usage metrics. They're visible only in three places: the `claude.ai/settings/usage` page, the Claude Code CLI warning messages, and the internal API that powers that settings page. None of those help when you're away from your laptop.

This app fills the gap by piggybacking on the same internal endpoint your browser uses – with the same auth, on your device, no third-party servers.

## How it works

1. First launch opens a `WKWebView` pointing to `claude.ai/login`
2. You log in normally (including MFA, SSO, whatever you use)
3. The app captures your session cookies into the iOS Keychain
4. On a schedule, the app makes an authenticated GET to `claude.ai/api/organizations/{org_id}/usage` and parses the response
5. Snapshot is shared via App Group with the widget extension and watchOS app

When the cookies expire (typically every ~2 weeks), the app shows a banner prompting you to log in again. Nothing else needs to happen.

**There is no backend.** The app talks directly to claude.ai from your device. Your credentials never leave your phone.

For technical details and design rationale, see [`docs/PRD.md`](docs/PRD.md).

## Installation

This project is **not** on the App Store and won't be – see [Disclaimer](#disclaimer) below for why. You build and sideload it yourself.

Quick start:

```bash
git clone https://github.com/kacper-cranto/claude-monitor.git
cd claude-monitor
open ClaudeMonitor/ClaudeMonitor.xcodeproj
```

Then follow **[SETUP.md](SETUP.md)** for step-by-step instructions on:
- changing bundle IDs and App Group to your own
- setting your Apple Developer Team
- registering App Group in Developer Portal
- adding required capabilities (App Groups, Keychain Sharing, Background Modes)
- building and installing on iPhone + Apple Watch

Requirements:
- Xcode 16+
- Apple Developer account (free Personal Team works for sideload, paid required for App Groups and TestFlight)
- iOS 18+ on the target device
- watchOS 11+ for watch features

## Privacy

Everything is local. Specifically:

- Session cookies are stored in the iOS Keychain on your device
- Cookies are shared between the main app, the widget, and the watch app via App Group + Keychain access groups – never over the network
- The app makes one HTTPS call: directly to `claude.ai`. No analytics, no telemetry, no third-party endpoints, no remote logging
- There is no server, no database, no account
- Source code is fully readable. Audit it.

If you delete the app, all stored cookies are removed with it.

## Disclaimer

Claude Monitor is an **unofficial** community tool. It is not affiliated with, endorsed by, or sponsored by Anthropic, PBC. "Claude" is a trademark of Anthropic.

The app accesses an internal, undocumented endpoint of `claude.ai`. This means:

- The endpoint may change or break at any time without notice
- Use of this tool may be against Anthropic's Terms of Service depending on interpretation – you use it at your own risk
- This tool will not be published to the App Store. It is intended strictly for personal use by individuals who built and sideloaded it themselves on their own developer accounts.

If you are an Anthropic representative and would like this project taken down or modified, please open an issue and I will respond promptly.

## Limitations

- Requires periodic re-login (cookies expire every ~2 weeks)
- iOS background refresh is non-deterministic – the widget updates roughly every 15 minutes, not on demand
- The Apple Watch app requires the iPhone to be in range or on the same Wi-Fi (no independent cellular fetch in v1)
- Internal API can change without warning; if it does, the app will show "Outdated" and require an update

## Roadmap

**v1 (current):**
- Main app + Home Screen widget + Watch complication
- Manual + background refresh
- Pro/Max subscription session + weekly metrics

**v2 (maybe, no commitments):**
- Push notifications at usage thresholds (80%, 95%)
- Per-model breakdown (Sonnet / Opus / Imagine separately)
- Burn-rate prediction ("at current pace, you'll hit limit in ~X minutes")
- Live Activity / Dynamic Island
- Standalone watch app with independent cellular fetch

## Contributing

Issues, PRs, forks welcome. Discussions about features and architecture happen in GitHub Issues – open one before sending a large PR so we don't duplicate effort.

If you're an iOS or watchOS developer who wants to harden the cookie capture, improve the widget refresh strategy, or port this to macOS menu bar – please reach out.

## License

MIT. See [LICENSE](LICENSE).

## Author

Built by [Kacper](https://github.com/kacper-cranto) because pulling up `claude.ai/settings/usage` on his phone in the middle of coding session got old.

Inspired by [Clawdmeter](https://github.com/Hermann-Haraldsson/clawdmeter) – the hardware version of this idea.
