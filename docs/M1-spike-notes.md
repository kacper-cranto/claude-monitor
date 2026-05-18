# M1 Spike – ClaudeUsage

Cel: udowodnić end-to-end ścieżkę `WKWebView login → cookies → fetch usage`.

## Setup w Xcode (~5 min)

1. Xcode → File → New → Project → iOS App
2. Product Name: `ClaudeUsage`, Bundle ID: `dev.kacper.claudeusage`, Interface: SwiftUI, Language: Swift
3. Min iOS: 17.0
4. Skasuj wygenerowany `ContentView.swift`
5. Wrzuć 4 pliki z tego folderu (`AuthWebView.swift`, `CookieStore.swift`, `UsageService.swift`, `ContentView.swift`) do projektu (drag&drop, "Copy items if needed")
6. Build → Run na symulatorze albo iPhone

## Flow testowy

W apce są 3 przyciski, klikasz po kolei:

1. **Login via claude.ai** → otwiera WebView, logujesz się normalnie (łącznie z MFA jeśli masz). Po udanym loginie sheet się sam zamyka i status pokazuje "Saved N cookies".
2. **Discover org_id** → puka po `/api/organizations`, dumpuje raw JSON do Xcode console. **Tu jest cała niewiadoma R-4 z PRD.**
3. **Fetch usage** → puka po `/api/organizations/{org_id}/usage`, dumpuje JSON i parsuje na strukturę.

## Co raportujesz po M1

### Scenariusz A: wszystko zadziałało

- Liczby się zgadzają z `claude.ai/settings/usage`
- W konsoli widać raw JSON z `/api/organizations` – kopiuj go i prześlij, to wpłynie na finalny model w M2

### Scenariusz B: `/api/organizations` zwraca coś innego niż się spodziewam

W console zobaczysz strukturę response'u. Najpopularniejsze odchyłki:

- Zwrot zawinięty w `{"data": [...]}` → trzeba dopisać wrapper struct
- Zwrot `{"organizations": [...]}` → analogicznie
- Endpoint zwraca 404 → spróbujemy `/api/bootstrap`, `/api/account`, `/api/me`
- Endpoint zwraca 200 ale pole nazywa się `id` zamiast `uuid` → poprawka 1-linijkowa w `Organization` struct

### Scenariusz C: 401/403 albo Cloudflare challenge

Cookies nie przeszły. Trzy możliwe przyczyny:

- `HTTPCookieStorage` w `URLSession` nie dostał wszystkich potrzebnych ciastek (kandydaci: `sessionKey`, `lastActiveOrg`, `cf_clearance`, `__cf_bm`)
- Cloudflare wystawił JS challenge na nową sesję URLSession (R-3 z PRD)
- Sesja claude.ai wymaga `User-Agent` matchingu z tego, który widział podczas logowania

Fallback (M1.5): wykonujemy fetch z poziomu `WKWebView` przez `evaluateJavaScript` i `fetch()`, zamiast `URLSession`. Wtedy używamy *tej samej* sesji co browser. Wolniejsze ale na 100% przechodzi.

## Czego TO NIE robi (zostawione na M2-M6)

- Cookies są w UserDefaults, nie w Keychain (Keychain w M3 z App Group)
- Brak App Group / Widget Extension / Watch
- Brak background refresh
- Brak persystencji parsed snapshotu
- Brak error UI (tylko text status)
- Brak App Group / WatchConnectivity

To wszystko świadomie, bo M1 = "czy ścieżka w ogóle działa".
