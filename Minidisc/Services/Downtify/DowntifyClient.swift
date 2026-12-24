import Foundation

nonisolated struct DowntifyResult: Identifiable, Sendable {
    let id: String
    let title: String
    let subtitle: String
    let coverURL: URL?
    let songs: Data
    let playlistURL: String?
}

nonisolated enum DowntifyError: Error {
    case invalidURL, unauthorized, server, invalidResponse, proxySignIn
    var message: String {
        switch self {
        case .proxySignIn: String(localized: "Sign in to Umbrel before connecting to Downtify.")
        case .invalidURL: String(localized: "Enter a valid Downtify server URL.")
        case .unauthorized: String(localized: "Downtify rejected the credentials. Reconnect to continue.")
        case .server: String(localized: "Could not complete the request on Downtify. Try again.")
        case .invalidResponse: String(localized: "This Downtify server returned an unsupported response.")
        }
    }
}

actor DowntifyClient {
    let baseURL: URL
    let token: String
    let session: URLSession

    init(url: String, token: String = "", session: URLSession? = nil, cookies: [DowntifyCookie] = []) throws {
        guard let base = URL(string: url.trimmingCharacters(in: .whitespacesAndNewlines)),
              ["http", "https"].contains(base.scheme?.lowercased() ?? ""), base.host != nil,
              base.user == nil, base.password == nil, base.query == nil, base.fragment == nil else {
            throw DowntifyError.invalidURL
        }
        baseURL = base
        self.token = token
        if let session {
            self.session = session
        } else {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.httpCookieStorage?.setCookies(cookies.compactMap(\.httpCookie), for: base, mainDocumentURL: base)
            self.session = URLSession(configuration: configuration)
        }
    }

    func request(_ path: String, query: [URLQueryItem] = [], body: Data? = nil) async throws -> Data {
        var components = URLComponents(url: baseURL.appendingPathComponent(path), resolvingAgainstBaseURL: false)!
        if !query.isEmpty { components.queryItems = query }
        var request = URLRequest(url: components.url!)
        request.timeoutInterval = 45
        request.httpMethod = body == nil ? "GET" : "POST"
        request.httpBody = body
        if body != nil { request.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        if !token.isEmpty { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        let (data, response) = try await session.data(for: request)
        guard let response = response as? HTTPURLResponse else { throw DowntifyError.invalidResponse }
        if response.url?.path.contains("app-auth") == true {
            throw DowntifyError.proxySignIn
        }
        if response.statusCode == 401 || response.statusCode == 403 { throw DowntifyError.unauthorized }
        guard (200..<300).contains(response.statusCode) else { throw DowntifyError.server }
        if response.value(forHTTPHeaderField: "Content-Type")?.contains("text/html") == true {
            throw DowntifyError.invalidResponse
        }
        return data
    }

    func signIn(username: String, password: String) async throws -> String {
        let body = try JSONSerialization.data(withJSONObject: ["username": username, "password": password,
                                                               "device_name": "fMusic", "platform": "ios"])
        let data = try await request("api/auth/token", body: body)
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let token = object["token"] as? String, !token.isEmpty else { throw DowntifyError.invalidResponse }
        return token
    }

    func search(_ query: String) async throws -> [DowntifyResult] {
        if let url = URL(string: query), ["http", "https"].contains(url.scheme?.lowercased() ?? "") {
            let data = try await request("api/url/resolve", query: [.init(name: "url", value: query)])
            guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let tracks = object["tracks"] as? [[String: Any]] else { throw DowntifyError.invalidResponse }
            guard !tracks.isEmpty else { return [] }
            if object["kind"] as? String == "playlist" || object["kind"] as? String == "album" {
                return [DowntifyResult(id: query, title: object["name"] as? String ?? query,
                    subtitle: object["subtitle"] as? String ?? "", coverURL: (object["cover_url"] as? String).flatMap(URL.init(string:)),
                    songs: try JSONSerialization.data(withJSONObject: tracks),
                    playlistURL: object["kind"] as? String == "playlist" ? query : nil)]
            }
            return try results(tracks)
        }
        let data = try await request("api/songs/search", query: [.init(name: "query", value: query)])
        guard let tracks = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { throw DowntifyError.invalidResponse }
        return try results(tracks)
    }

    private func results(_ tracks: [[String: Any]]) throws -> [DowntifyResult] {
        try tracks.enumerated().map { index, track in
            DowntifyResult(id: track["song_id"] as? String ?? track["url"] as? String ?? "\(index)",
                title: track["name"] as? String ?? track["title"] as? String ?? "",
                subtitle: track["artist"] as? String ?? track["artist_name"] as? String ?? "",
                coverURL: (track["cover_url"] as? String).flatMap(URL.init(string:)),
                songs: try JSONSerialization.data(withJSONObject: [track]), playlistURL: nil)
        }
    }

    func download(_ result: DowntifyResult) async throws {
        var body: [String: Any] = ["songs": try JSONSerialization.jsonObject(with: result.songs), "generate_m3u": true]
        if let url = result.playlistURL { body["playlist_url"] = url }
        _ = try await request("api/download/batch", body: JSONSerialization.data(withJSONObject: body))
    }
}
