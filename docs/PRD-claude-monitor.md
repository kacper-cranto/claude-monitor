# PRD: Claude Monitor (iOS + watchOS)

**Wersja:** 1.0 (draft v1)
**Autor:** Kacper + Claude
**Data:** 2026-05-18
**Status:** Ready for build, czeka na 2 decyzje (sekcja 13)

---

## 1. Kontekst i problem

Anthropic Claude Max nie udostępnia natywnego sposobu monitorowania zużycia limitów (5-godzinnej sesji oraz 7-dniowego okna tygodniowego) poza panelem `claude.ai/settings/usage`. Power user Claude Code i claude.ai potrzebuje szybkiego dostępu do tych liczników z telefonu i zegarka – żeby decydować "czy odpalam jeszcze jeden duży task, czy lepiej poczekać do resetu".

Brzytwa: 90% wartości tego produktu sprowadza się do jednej liczby widocznej w prawym górnym rogu tarczy Apple Watch.

## 2. Cele (v1)

W aplikacji widoczne **4 metryki**:

1. `%` zużycia bieżącej sesji 5-godzinnej (`five_hour.utilization`)
2. Czas do resetu bieżącej sesji (`five_hour.resets_at`)
3. `%` zużycia tygodniowego, all models (`seven_day.utilization`)
4. Czas do resetu okna tygodniowego (`seven_day.resets_at`)

Widget na iPhone (Home Screen + Lock Screen) → metryki 1+2.
Complication na Apple Watch → metryki 1+2.
Autoryzacja jednorazowa przez WebView z claude.ai, auto-refresh w tle bez interwencji użytkownika.

## 3. Non-goals (świadomie pomijamy w v1)

- Push notifications przy progach (np. 80%, 95%) → v2
- Historia / wykresy zużycia → v2
- Multi-account / multi-org → v2 (v1 zakłada jedną organizację)
- Rozbicie weekly per model (Sonnet only, Opus, Imagine) – dane zbierane, ale nie renderowane w v1
- Publikacja w App Store – projekt sideload / TestFlight only (decyzja świadoma, sekcja 9)

## 4. User stories

| ID | Story |
|----|-------|
| US-1 | Jako użytkownik Max, otwieram apkę i w 1 sekundę widzę ile zostało w bieżącej sesji, żeby zdecydować czy zaczynam nowy duży task. |
| US-2 | Jako użytkownik Max, mam widget na ekranie głównym iPhone'a pokazujący % bieżącej sesji, więc nie muszę otwierać apki. |
| US-3 | Jako użytkownik Max, mam complication na Apple Watch (prawy górny róg Modular Ultra) pokazującą % bieżącej sesji. |
| US-4 | Loguję się raz przez claude.ai i nie jestem proszony o re-login częściej niż co ~2 tygodnie. |
| US-5 | Apka odświeża dane w tle, bez konieczności ręcznego otwierania. |

## 5. Wymagania funkcjonalne

### FR-1: Autoryzacja przez WebView

- Pierwszy launch (lub po wygaśnięciu sesji) → `WKWebView` ładuje `https://claude.ai/login`
- Po pomyślnym logowaniu apka:
  - wyciąga session cookies (httpOnly) przez `WKHTTPCookieStore.getAllCookies`
  - zapisuje cookies w Keychain z `kSecAttrAccessibleAfterFirstUnlock`, w accessGroup dzielonym między iOS app, widget extension i watchOS app
  - wykrywa `organization_id` (sposób – sekcja 13, open question R-4)
- Wygaśnięcie cookie (HTTP 401 z usage endpointa) → in-app banner "Zaloguj się ponownie" + shortcut do flow

### FR-2: Pobieranie danych

- Endpoint: `GET https://claude.ai/api/organizations/{org_id}/usage`
- Headers: cookies z Keychain + realistic `User-Agent`
- Częstotliwość:
  - **Foreground** (apka aktywna): fetch przy uruchomieniu + auto co 60s
  - **Background**: `BGAppRefreshTask` co ~15 min (iOS decyduje finalnie)
  - **Widget**: `TimelineProvider` z 4 wpisami co 15 min, snapshot na timeline reload
- Parsowanie do `UsageSnapshot` (sekcja 8)
- Snapshot zapisywany do shared App Group container (JSON file) – widget i Watch czytają stamtąd, bez ponownego call'a sieciowego

### FR-3: Main view (iOS)

- 4 sekcje (Session %, Session reset, Weekly %, Weekly reset)
- Każda sekcja: tytuł, duży %, pasek postępu, "Resets in Xh Ym" / "Resets Thu 7:59 AM"
- Layout: pionowy stack, czytelny na małym ekranie
- Pull-to-refresh wymusza fetch
- Stan błędu: "Ostatnia aktualizacja: HH:mm. Spróbuj ponownie." + retry button

### FR-4: Main view (watchOS)

- 2 sekcje (session + weekly), ten sam układ co iOS, węższy
- Long press / Digital Crown swipe down → "Refresh now"

### FR-5: Widget (iOS)

- Families: `systemSmall`, `systemMedium`, `accessoryRectangular` (Lock Screen), `accessoryCircular` (Lock Screen)
- Treść: `five_hour.utilization` + countdown do `five_hour.resets_at`
- Tap → deep link otwierający main view

### FR-6: Complications (watchOS)

- Families: `accessoryCorner`, `accessoryCircular`, `accessoryRectangular`, `accessoryInline`
- Treść: `five_hour.utilization` jako tekst lub gauge
- Tap → otwiera watch app

## 6. Wymagania niefunkcjonalne

- **Battery footprint na zegarku**: w v1 zero dedykowanych network calls inicjowanych z Watch. Wszystkie fetche idą przez iPhone, Watch konsumuje snapshot przez App Group / WatchConnectivity (decyzja w sekcji 13, R-6).
- **Calls do claude.ai**: max ~100 dziennie (1× / 15 min × 24h). Dla kontekstu: jeden aktywny user Claude Code generuje setki calls dziennie – ten ruch jest niewidoczny w noise floorze.
- **Zero komercyjnej infry**: brak VPS, brak DB, brak APNs. Wszystko client-side. Apka jest samowystarczalna na poziomie iCloud sync między urządzeniami konta Apple użytkownika.
- **Dane wrażliwe** (session cookies): wyłącznie w Keychain, nigdy nie logowane, nie wysyłane nigdzie poza claude.ai.

## 7. Architektura

```
┌──────────────────────────────────────────────────┐
│  iOS App (Swift + SwiftUI)                        │
│  ├─ AuthFlow (WKWebView + WKHTTPCookieStore)      │
│  ├─ UsageService (URLSession + cookie auth)       │
│  ├─ SnapshotStore (App Group file)                │
│  └─ KeychainStore (cookies + org_id)              │
└──────────────────────────────────────────────────┘
            │ shares: App Group + Keychain
            ▼
┌────────────────────────┐    ┌──────────────────────┐
│  Widget Extension      │    │  watchOS App          │
│  (reads SnapshotStore) │    │  + Complications      │
└────────────────────────┘    └──────────────────────┘
```

Single Xcode workspace, 3 targets: **iOS App**, **Widget Extension**, **watchOS App**.

- App Group ID: `group.dev.kacper.claudeusage` (placeholder, do podmiany)
- Keychain Access Group: `$(AppIdentifierPrefix).dev.kacper.claudeusage`
- Bundle IDs: `dev.kacper.claudeusage[.widget|.watchapp]`

## 8. Data contract (potwierdzony empirycznie 2026-05-18)

**Endpoint:** `GET https://claude.ai/api/organizations/{org_id}/usage`

**Auth:** session cookies z claude.ai (jak z przeglądarki)

**Response:**

```json
{
  "five_hour": {
    "utilization": 12.0,
    "resets_at": "2026-05-18T14:59:59.723286+00:00"
  },
  "seven_day": {
    "utilization": 48.0,
    "resets_at": "2026-05-21T05:59:59.723314+00:00"
  },
  "seven_day_sonnet": { "utilization": 5.0, "resets_at": "..." },
  "seven_day_opus": null,
  "seven_day_omelette": { "utilization": 0.0, "resets_at": null },
  "seven_day_oauth_apps": null,
  "seven_day_cowork": null,
  "tangelo": null,
  "iguana_necktie": null,
  "omelette_promotional": null,
  "extra_usage": { "is_enabled": false, "monthly_limit": null, ... }
}
```

**Model w Swifcie:**

```swift
struct UsageWindow: Codable {
    let utilization: Double      // 0-100
    let resetsAt: Date           // ISO 8601 z TZ
    
    enum CodingKeys: String, CodingKey {
        case utilization
        case resetsAt = "resets_at"
    }
}

struct UsageSnapshot: Codable {
    let fiveHour: UsageWindow
    let sevenDay: UsageWindow
    let sevenDaySonnet: UsageWindow?
    let sevenDayOpus: UsageWindow?
    let sevenDayOmelette: UsageWindow?      // codename: Claude Design / Imagine
    let fetchedAt: Date
    
    enum CodingKeys: String, CodingKey {
        case fiveHour = "five_hour"
        case sevenDay = "seven_day"
        case sevenDaySonnet = "seven_day_sonnet"
        case sevenDayOpus = "seven_day_opus"
        case sevenDayOmelette = "seven_day_omelette"
        case fetchedAt
    }
}
```

V1 używa tylko `fiveHour` i `sevenDay`. Pozostałe pola są persystowane na potrzeby v2.

**Codenamy Anthropica** (`tangelo`, `iguana_necktie`, `omelette`, `omelette_promotional`) – wewnętrzne nazwy projektów, traktować jako nietrwałe, ignorować jeśli zmienią się klucze.

## 9. Risks & mitigation

| # | Risk | Mitigation |
|---|------|-----------|
| R-1 | Wewnętrzny endpoint `/api/organizations/.../usage` zmienia się bez warning | Fail-soft: widget pokazuje "Outdated" zamiast crashować. Lokalna telemetria 4xx/5xx (np. logi w on-device console). |
| R-2 | Cookie z claude.ai wymaga częstszego re-login niż założone 2 tygodnie | Empiryczny test po M1, ewentualnie prompt "Re-login required" zachowujący preferences |
| R-3 | Cloudflare wystawia JS challenge na powtarzane URLSession calle | Fallback transport: hidden `WKWebView` wykonujący XHR i raportujący do native przez `WKScriptMessageHandler`. Wolniejsze, więcej RAM-u, ale przechodzi |
| R-4 | Discovery `organization_id` jest nieudokumentowane | Spike w M1: sniffować response `/api/bootstrap` lub `/api/account`. Plan B: po pierwszym logowaniu user wkleja `org_id` z URL claude.ai (jednorazowo) |
| R-5 | Anthropic ToS zakazuje automated access do claude.ai web | Świadoma decyzja: TestFlight personal only, brak App Store, brak public share. Apka nie skaluje claude.ai – 100 GET-ów dziennie z jednego konta nie generuje load problem. |
| R-6 | Apple Watch standalone (cellular Ultra bez iPhone'a w zasięgu) nie dostaje fresh data | v1: dokumentacja "wymaga iPhone'a w zasięgu lub Wi-Fi shared". v2: independent watch app z własnym cookie store |
| R-7 | Background refresh na iOS jest niedeterministyczny – system może opóźnić | Zawsze pokazywać "Last updated HH:mm" – user musi rozumieć że to nie jest live. Widget tap → otwiera apkę → instant refresh. |

## 10. Milestones

| M | Zakres | Estymata |
|---|--------|----------|
| **M1** | Spike: WebView auth + cookie capture + 1 udany call do usage endpointa, drukowanie JSON do console. Wyjaśnia R-4 (org_id discovery). | 0.5 dnia |
| **M2** | iOS app: pełny main view 4 metryk, foreground refresh, error states, pull-to-refresh | 1 dzień |
| **M3** | App Group + Keychain sharing + persystencja snapshotu w shared container | 0.5 dnia |
| **M4** | Widget extension: 4 family (systemSmall, systemMedium, accessoryRectangular, accessoryCircular) + `TimelineProvider` | 1 dzień |
| **M5** | watchOS app + 4 family complication (corner, circular, rectangular, inline) | 1 dzień |
| **M6** | Background refresh task (`BGAppRefreshTask`) + edge cases: cookie expiry, network down, 401 handling, "outdated" state | 1 dzień |
| **Total v1** | Shippable na własny telefon + Watch | **~5 dni focused work** |

## 11. Tech stack

- **Język:** Swift 5.9+
- **Frameworks:** SwiftUI, WidgetKit, WatchKit, BackgroundTasks, WebKit, Security (Keychain)
- **Min iOS:** 17 (potrzeba Lock Screen widgets i Interactive Widgets API)
- **Min watchOS:** 10 (potrzeba unified widget code path z iOS)
- **Dependencies:** zero (zero CocoaPods / SPM packages – wszystko ze stdlib + Apple frameworks)
- **Dev tooling:** Xcode 16+, Personal Team signing dla sideload, ewentualnie TestFlight Internal Group

## 12. v2 backlog (out of scope dla v1, do rozważenia)

- Push notifications przy progach (75%, 90%, 95%) – wymaga lokalnych notyfikacji wyzwalanych z widget timeline lub backendu z APNs
- Wykres burn rate (`%/h`) w main view
- Live Activity / Dynamic Island z licznikiem bieżącej sesji
- Multi-org support (jeśli user należy do więcej niż jednej organizacji Anthropica)
- Standalone watch app z własnym fetchem (dla cellular Ultra bez iPhone'a)
- Eksport historii zużycia do CSV / Health-like view
- Prediction: "Skończysz sesję za X minut przy obecnym tempie"

## 13. Open decisions blokujące start

Dwie rzeczy do potwierdzenia przed M1:

1. **Org_id strategy** – preferowane:
   - **A.** Spike z `/api/bootstrap` / `/api/account` w M1, jeśli zwraca user's orgs – tym pójdziemy
   - **B.** Plan B: po pierwszym logowaniu user wkleja `org_id` ze swojego URL'a `https://claude.ai/api/organizations/{org_id}/usage` (jednorazowo, do Keychain)
   
   Rekomendacja: zaczynamy od A, jak będzie >2h kopania, fallback do B.

2. **Branding** – jakaś nazwa? Working title to "Claude Monitor", ale to nudne. Sugestie: **Klaudometr** (kalka z Clawdmetera w PL), **MaxWatch**, **Tokencap**, **CClock**. Wpływa na bundle ID, app icon, copy w UI.

---

*Po zatwierdzeniu PRD następny krok: setup Xcode workspace + M1 spike.*
