import Foundation
import Security

/// Persistuje claude.ai session cookies w iOS Keychain (Security.framework) z
/// `kSecAttrAccessibleAfterFirstUnlock`. `accessGroup` jest opcjonalny – ustawiamy go
/// gdy Keychain Sharing entitlement jest aktywny i chcemy podzielić cookies z widget
/// extension (M4) lub watchOS app (M5).
///
/// Auto-migracja: pierwsze uruchomienie z tym backendem przepisuje istniejące
/// UserDefaults storage z M1 spike do Keychain i czyści UserDefaults.
final class CookieStore {
    static let shared = CookieStore()

    private struct StoredCookie: Codable {
        let name: String
        let value: String
        let domain: String
        let path: String
        let expiresAt: Date?
        let isSecure: Bool
        let isHTTPOnly: Bool
    }

    private let service = "claude_session_cookies_v1"
    private let account = "default"
    private let accessGroup: String?
    private let legacyDefaults: UserDefaults
    private let legacyKey = "claude_session_cookies_v1"

    init(accessGroup: String? = nil, legacyDefaults: UserDefaults = .standard) {
        self.accessGroup = accessGroup
        self.legacyDefaults = legacyDefaults
        migrateFromUserDefaultsIfNeeded()
    }

    // MARK: - Public API

    func save(_ cookies: [HTTPCookie]) {
        let stored = cookies.map { c in
            StoredCookie(
                name: c.name, value: c.value,
                domain: c.domain, path: c.path,
                expiresAt: c.expiresDate,
                isSecure: c.isSecure, isHTTPOnly: c.isHTTPOnly
            )
        }
        guard let data = try? JSONEncoder().encode(stored) else { return }
        writeKeychain(data: data)
        print("[CookieStore] Saved \(cookies.count) cookies to Keychain")
    }

    func load() -> [HTTPCookie] {
        guard let data = readKeychain(),
              let stored = try? JSONDecoder().decode([StoredCookie].self, from: data)
        else { return [] }

        return stored.compactMap { s in
            var props: [HTTPCookiePropertyKey: Any] = [
                .name: s.name,
                .value: s.value,
                .domain: s.domain,
                .path: s.path,
                .secure: s.isSecure ? "TRUE" : "FALSE"
            ]
            if let exp = s.expiresAt {
                props[.expires] = exp
            }
            return HTTPCookie(properties: props)
        }
    }

    func clear() {
        deleteKeychain()
    }

    var hasCookies: Bool {
        readKeychain() != nil
    }

    // MARK: - Keychain ops

    private func baseQuery() -> [String: Any] {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        if let accessGroup {
            query[kSecAttrAccessGroup as String] = accessGroup
        }
        return query
    }

    private func writeKeychain(data: Data) {
        // SecItemAdd nie nadpisuje – delete first, then add.
        SecItemDelete(baseQuery() as CFDictionary)

        var attributes = baseQuery()
        attributes[kSecValueData as String] = data
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock

        let status = SecItemAdd(attributes as CFDictionary, nil)
        if status != errSecSuccess {
            print("[CookieStore] SecItemAdd failed: OSStatus=\(status)")
        }
    }

    private func readKeychain() -> Data? {
        var query = baseQuery()
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess else {
            if status != errSecItemNotFound {
                print("[CookieStore] SecItemCopyMatching failed: OSStatus=\(status)")
            }
            return nil
        }
        return result as? Data
    }

    private func deleteKeychain() {
        let status = SecItemDelete(baseQuery() as CFDictionary)
        if status != errSecSuccess && status != errSecItemNotFound {
            print("[CookieStore] SecItemDelete failed: OSStatus=\(status)")
        }
    }

    // MARK: - Migration from M1 spike (UserDefaults backend)

    private func migrateFromUserDefaultsIfNeeded() {
        guard readKeychain() == nil,
              let data = legacyDefaults.data(forKey: legacyKey) else { return }
        writeKeychain(data: data)
        legacyDefaults.removeObject(forKey: legacyKey)
        print("[CookieStore] Migrated cookies from UserDefaults → Keychain")
    }
}
