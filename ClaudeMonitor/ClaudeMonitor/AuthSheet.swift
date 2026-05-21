import SwiftUI
import WebKit

/// Sheet z WebView do logowania na claude.ai. Pod spodem pasek z Cancel + "Save & continue".
///
/// Auto-detekcja loginu (heurystyka w `AuthWebView`) bywa zawodna na SPA, więc główną ścieżką
/// jest manualny przycisk "Save & continue" – user klika go, gdy widzi że jest zalogowany.
struct AuthSheet: View {
    let onComplete: ([HTTPCookie]) -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            AuthWebView { cookies in
                onComplete(cookies)
            }
            .ignoresSafeArea(.container, edges: .top)

            HStack(spacing: 12) {
                Button(role: .cancel, action: onCancel) {
                    Text("Cancel")
                }
                .buttonStyle(.bordered)

                Spacer()

                Button(action: captureCookiesManually) {
                    Label("Save & continue", systemImage: "checkmark.circle.fill")
                }
                .buttonStyle(.borderedProminent)
            }
            .padding()
            .background(.regularMaterial)
        }
    }

    private func captureCookiesManually() {
        Task { @MainActor in
            let cookies = await withCheckedContinuation { continuation in
                WKWebsiteDataStore.default().httpCookieStore.getAllCookies { cookies in
                    continuation.resume(returning: cookies)
                }
            }
            let claudeCookies = cookies.filter {
                $0.domain.contains("claude.ai") || $0.domain.contains("anthropic")
            }
            print("[AuthSheet] Manual capture: \(claudeCookies.count) claude.ai cookies")
            guard !claudeCookies.isEmpty else { return }
            onComplete(claudeCookies)
        }
    }
}
