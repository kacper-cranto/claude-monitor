import Foundation
import Observation
import WebKit

/// Stan + side-effecty dla widoku głównego. Cache'uje `org_id` w UserDefaults, żeby
/// nie strzelać do `/api/organizations` przy każdym refreshu.
///
/// SWIFT_DEFAULT_ACTOR_ISOLATION=MainActor sprawia, że klasa jest @MainActor implicit.
@Observable
final class UsageStore {
    /// Shared production instance – używane przez SwiftUI views i background task handler
    /// (oba muszą widzieć ten sam state). Testy mogą tworzyć własne instancje przez init.
    static let shared = UsageStore()

    enum ErrorKind: Equatable {
        case network
        case decoding
        case other(String)
    }

    private(set) var snapshot: UsageResponse?
    private(set) var lastUpdated: Date?
    private(set) var isLoading = false
    private(set) var error: ErrorKind?
    private(set) var needsReauth = false
    private(set) var hasCookies: Bool

    private let orgIdKey = "claude_org_id_v1"
    private let defaults: UserDefaults
    private let cookieStore: CookieStore
    private let service: UsageService
    private let snapshotStore: SnapshotStore

    init(defaults: UserDefaults = .standard,
         cookieStore: CookieStore = .shared,
         service: UsageService = .shared,
         snapshotStore: SnapshotStore = .shared) {
        self.defaults = defaults
        self.cookieStore = cookieStore
        self.service = service
        self.snapshotStore = snapshotStore
        self.hasCookies = cookieStore.hasCookies

        // Offline-first: hydratuj UI z cache'a zanim live refresh dobiegnie.
        if let cached = snapshotStore.load() {
            self.snapshot = cached.response
            self.lastUpdated = cached.fetchedAt
        }
    }

    func refresh() async {
        guard hasCookies else { return }
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }

        do {
            let orgId: String
            if let cached = defaults.string(forKey: orgIdKey) {
                orgId = cached
            } else {
                orgId = try await service.discoverOrganizationId()
                defaults.set(orgId, forKey: orgIdKey)
            }

            let usage = try await service.fetchUsage(orgId: orgId)
            let now = Date()
            snapshot = usage
            lastUpdated = now
            snapshotStore.save(usage, fetchedAt: now)
            WatchSyncService.shared.send(usage, fetchedAt: now)
            error = nil
            needsReauth = false
        } catch let svc as UsageService.ServiceError {
            handleServiceError(svc)
        } catch is CancellationError {
            // cichy noop – task ubity przez scenePhase change
        } catch {
            self.error = .network
        }
    }

    func handleAuthSuccess(cookies: [HTTPCookie]) {
        cookieStore.save(cookies)
        hasCookies = true
        needsReauth = false
        error = nil
        Task { await refresh() }
    }

    func signOut() {
        cookieStore.clear()
        snapshotStore.clear()
        defaults.removeObject(forKey: orgIdKey)
        snapshot = nil
        lastUpdated = nil
        error = nil
        needsReauth = false
        hasCookies = false
    }

    private func handleServiceError(_ svc: UsageService.ServiceError) {
        switch svc {
        case .unauthorized:
            // Session expired – kasujemy cookies, prosimy o re-login.
            // org_id zostawiamy w defaults, bo nie zmieni się po re-login na to samo konto.
            cookieStore.clear()
            hasCookies = false
            needsReauth = true
            error = nil
        case .noCookies:
            hasCookies = false
        case .decoding:
            error = .decoding
        case .noOrganizationFound:
            // Cache org_id mógł zwietrzeć, ale .noOrganizationFound leci tylko z discover,
            // więc cache był pusty – nie ma co kasować. Pokazujemy błąd.
            error = .other(svc.description)
        case .http:
            error = .other(svc.description)
        }
    }
}
