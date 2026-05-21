import SwiftUI
import WebKit

struct AuthWebView: UIViewRepresentable {
    let onAuthSuccess: ([HTTPCookie]) -> Void
    
    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        // Używamy default data store żeby cookies były persistent między launchami
        config.websiteDataStore = .default()
        
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        
        let url = URL(string: "https://claude.ai/login")!
        webView.load(URLRequest(url: url))
        return webView
    }
    
    func updateUIView(_ webView: WKWebView, context: Context) {}
    
    func makeCoordinator() -> Coordinator {
        Coordinator(onAuthSuccess: onAuthSuccess)
    }
    
    final class Coordinator: NSObject, WKNavigationDelegate {
        let onAuthSuccess: ([HTTPCookie]) -> Void
        private var captured = false
        
        init(onAuthSuccess: @escaping ([HTTPCookie]) -> Void) {
            self.onAuthSuccess = onAuthSuccess
        }
        
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            guard !captured, let url = webView.url else { return }
            
            print("[AuthWebView] didFinish: \(url.absoluteString)")
            
            // Heurystyka "user is logged in":
            // - host to claude.ai
            // - path NIE jest login/oauth/signup/onboarding flow
            // - to sugeruje, że jesteśmy już na stronie typu /chats, /new, /projects, lub na root
            let isAuthPath = url.path.contains("/login")
                || url.path.contains("/oauth")
                || url.path.contains("/signup")
                || url.path.contains("/onboarding")
            
            guard url.host == "claude.ai", !isAuthPath else { return }
            
            webView.configuration.websiteDataStore.httpCookieStore.getAllCookies { cookies in
                let claudeCookies = cookies.filter {
                    $0.domain.contains("claude.ai") || $0.domain.contains("anthropic")
                }
                
                print("[AuthWebView] Found \(claudeCookies.count) cookies on \(url.path)")
                for c in claudeCookies {
                    print("  - \(c.name) (\(c.domain)) HTTPOnly=\(c.isHTTPOnly)")
                }
                
                // Wymagamy żeby był jakiś session-like cookie, nie tylko cloudflare
                let hasSession = claudeCookies.contains { c in
                    let n = c.name.lowercased()
                    return n.contains("session") || n.contains("auth") || n == "sessionkey"
                }
                
                if hasSession {
                    self.captured = true
                    DispatchQueue.main.async {
                        self.onAuthSuccess(claudeCookies)
                    }
                }
            }
        }
    }
}
