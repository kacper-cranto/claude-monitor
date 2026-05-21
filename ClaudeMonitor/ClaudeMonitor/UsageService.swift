import Foundation

// MARK: - Models

struct UsageWindow: Codable {
    let utilization: Double
    // API zwraca `resets_at: null` dla nieaktywnych okien (np. omelette przy utilization=0).
    let resetsAt: Date?

    enum CodingKeys: String, CodingKey {
        case utilization
        case resetsAt = "resets_at"
    }
}

struct UsageResponse: Codable {
    let fiveHour: UsageWindow
    let sevenDay: UsageWindow
    let sevenDaySonnet: UsageWindow?
    let sevenDayOpus: UsageWindow?
    let sevenDayOmelette: UsageWindow?  // codename: Claude Design / Imagine
    
    enum CodingKeys: String, CodingKey {
        case fiveHour = "five_hour"
        case sevenDay = "seven_day"
        case sevenDaySonnet = "seven_day_sonnet"
        case sevenDayOpus = "seven_day_opus"
        case sevenDayOmelette = "seven_day_omelette"
    }
}

/// Kształt potwierdzony empirycznie w M1: tablica obiektów z `uuid` i `capabilities`.
/// User może mieć wiele orgów (Max, API evaluation, etc.) – filtrujemy po `capabilities`.
struct Organization: Decodable {
    let uuid: String
    let name: String?
    let capabilities: [String]?

    enum CodingKeys: String, CodingKey {
        case uuid, name, capabilities
    }
}

// MARK: - Service

final class UsageService {
    static let shared = UsageService()
    
    enum ServiceError: Error, CustomStringConvertible {
        case noCookies
        case unauthorized
        case http(Int, String)
        case noOrganizationFound
        case decoding(String)
        
        var description: String {
            switch self {
            case .noCookies: return "No cookies saved – login first"
            case .unauthorized: return "401 – cookies expired, re-login"
            case .http(let code, let body): return "HTTP \(code): \(body.prefix(200))"
            case .noOrganizationFound: return "Could not extract org_id from /api/organizations response"
            case .decoding(let msg): return "Decoding error: \(msg)"
            }
        }
    }
    
    private let cookieStore = CookieStore.shared
    
    // MARK: Discovery
    
    func discoverOrganizationId() async throws -> String {
        let data = try await get(path: "/api/organizations")

        let orgs: [Organization]
        do {
            orgs = try JSONDecoder().decode([Organization].self, from: data)
        } catch {
            throw ServiceError.decoding(String(describing: error))
        }

        // Preferencja: claude_max > claude_pro > pierwsza org (API-only nie ma usage endpointa)
        let chosen = orgs.first(where: { ($0.capabilities ?? []).contains("claude_max") })
            ?? orgs.first(where: { ($0.capabilities ?? []).contains("claude_pro") })
            ?? orgs.first

        guard let org = chosen else { throw ServiceError.noOrganizationFound }
        return org.uuid
    }
    
    // MARK: Usage
    
    func fetchUsage(orgId: String) async throws -> UsageResponse {
        let data = try await get(path: "/api/organizations/\(orgId)/usage")
        
        #if DEBUG
        // Pełny dump body tylko w DEBUG – w Release nie chcemy logować response (zawiera
        // pola które są związane z kontem usera, nawet jeśli sesja jest tylko na device).
        print("[UsageService] /api/organizations/\(orgId)/usage response:")
        print(String(data: data, encoding: .utf8) ?? "<binary>")
        #endif
        
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom(Self.decodeISO8601)
        
        do {
            return try decoder.decode(UsageResponse.self, from: data)
        } catch {
            throw ServiceError.decoding(String(describing: error))
        }
    }
    
    // MARK: HTTP helpers
    
    private func get(path: String) async throws -> Data {
        let cookies = cookieStore.load()
        guard !cookies.isEmpty else { throw ServiceError.noCookies }
        
        var req = URLRequest(url: URL(string: "https://claude.ai\(path)")!)
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue(
            "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1",
            forHTTPHeaderField: "User-Agent"
        )
        
        let header = HTTPCookie.requestHeaderFields(with: cookies)
        for (k, v) in header {
            req.setValue(v, forHTTPHeaderField: k)
        }
        
        let (data, resp) = try await URLSession.shared.data(for: req)
        guard let http = resp as? HTTPURLResponse else {
            throw ServiceError.http(-1, "no response")
        }
        
        switch http.statusCode {
        case 200: return data
        case 401, 403: throw ServiceError.unauthorized
        default:
            let body = String(data: data, encoding: .utf8) ?? ""
            throw ServiceError.http(http.statusCode, body)
        }
    }
    
    // ISO 8601 z fractional seconds + TZ offset (np. "2026-05-18T14:59:59.723286+00:00")
    private static let isoFractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    
    private static let isoBasic: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()
    
    private static func decodeISO8601(_ decoder: Decoder) throws -> Date {
        let container = try decoder.singleValueContainer()
        let str = try container.decode(String.self)
        if let date = isoFractional.date(from: str) { return date }
        if let date = isoBasic.date(from: str) { return date }
        throw DecodingError.dataCorruptedError(
            in: container,
            debugDescription: "Cannot parse ISO 8601 date: \(str)"
        )
    }
}
