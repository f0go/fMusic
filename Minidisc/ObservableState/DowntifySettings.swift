import Foundation
import Observation

@Observable @MainActor
final class DowntifySettings {
    private(set) var baseURL: String
    private let defaults: UserDefaults
    private let keychain: any KeychainServiceProtocol
    private let tokenKey = "app.minidisc.downtify.token"
    private let cookiesKey = "app.minidisc.downtify.proxyCookies"
    private let urlKey = "app.minidisc.downtify.url"

    init(keychain: any KeychainServiceProtocol, defaults: UserDefaults = .standard) {
        self.keychain = keychain
        self.defaults = defaults
        baseURL = defaults.string(forKey: urlKey) ?? ""
    }

    func connect(url: String, username: String, password: String) async throws {
        let client = try DowntifyClient(url: url, cookies: await proxyCookies(for: url))
        let token = try await client.signIn(username: username, password: password)
        try await keychain.store(token, forKey: tokenKey)
        baseURL = url.trimmingCharacters(in: .whitespacesAndNewlines)
        defaults.set(baseURL, forKey: urlKey)
    }

    func client() async throws -> DowntifyClient {
        guard let token = try await keychain.retrieve(String.self, forKey: tokenKey) else { throw DowntifyError.unauthorized }
        return try DowntifyClient(url: baseURL, token: token, cookies: await proxyCookies(for: baseURL))
    }

    private nonisolated struct ProxySession: Codable, Sendable {
        let host: String
        let cookies: [DowntifyCookie]
    }

    func saveProxyCookies(_ cookies: [HTTPCookie], for url: String) async throws {
        guard let host = URL(string: url)?.host else { throw DowntifyError.invalidURL }
        let matching = cookies.filter {
            let domain = $0.domain.hasPrefix(".") ? String($0.domain.dropFirst()) : $0.domain
            return host == domain || host.hasSuffix("." + domain)
        }
        try await keychain.store(ProxySession(host: host, cookies: matching.map(DowntifyCookie.init)), forKey: cookiesKey)
    }

    private func proxyCookies(for url: String) async -> [DowntifyCookie] {
        guard let session = try? await keychain.retrieve(ProxySession.self, forKey: cookiesKey),
              session.host == URL(string: url)?.host else { return [] }
        return session.cookies
    }

    func disconnect() async throws {
        try await keychain.delete(forKey: tokenKey)
        try await keychain.delete(forKey: cookiesKey)
        defaults.removeObject(forKey: urlKey)
        baseURL = ""
    }
}
