import Foundation
import Testing
@testable import Minidisc

private nonisolated final class DowntifyProtocol: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let path = request.url!.path
        var status = 200
        var body = "{}"
        if request.value(forHTTPHeaderField: "Authorization") != "Bearer test-token" { status = 401 }
        else if path.hasSuffix("songs/search") {
            body = #"[{"song_id":"one","name":"Song","artist":"Artist","youtube_id":"video","custom_metadata":{"keep":true}}]"#
        } else if path.hasSuffix("url/resolve") {
            body = #"{"kind":"playlist","name":"Playlist","subtitle":"Owner","tracks":[{"song_id":"one","name":"Song","youtube_id":"video"},{"song_id":"two","name":"Other"}]}"#
        } else if path.hasSuffix("download/batch") {
            // URLSession may expose a body stream instead of httpBody.
            var data = request.httpBody
            if data == nil, let stream = request.httpBodyStream {
                stream.open()
                defer { stream.close() }
                var buffer = [UInt8](repeating: 0, count: 4096)
                var collected = Data()
                while stream.hasBytesAvailable {
                    let count = stream.read(&buffer, maxLength: buffer.count)
                    if count <= 0 { break }
                    collected.append(buffer, count: count)
                }
                data = collected
            }
            let object = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            let songs = object?["songs"] as? [[String: Any]]
            if songs?.first?["youtube_id"] as? String != "video" { status = 400 }
            if songs?.count == 2 && object?["playlist_url"] as? String != "https://open.spotify.com/playlist/example" { status = 400 }
            body = #"{"count":1,"job_ids":["one"]}"#
        }
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

struct DowntifyClientTests {
    private func client(token: String = "test-token") throws -> DowntifyClient {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [DowntifyProtocol.self]
        return try DowntifyClient(url: "https://fixture.invalid/downtify", token: token, session: URLSession(configuration: configuration))
    }

    @Test func searchPreservesProviderMetadataWhenQueuing() async throws {
        let client = try client()
        let results = try await client.search("Song")
        #expect(results.first?.title == "Song")
        let songs = try JSONSerialization.jsonObject(with: #require(results.first).songs) as! [[String: Any]]
        #expect((songs[0]["custom_metadata"] as? [String: Bool])?["keep"] == true)
        try await client.download(#require(results.first))
    }

    @Test func playlistResolvesAndQueuesAllTracksTogether() async throws {
        let client = try client()
        let results = try await client.search("https://open.spotify.com/playlist/example")
        #expect(results.count == 1)
        let result = try #require(results.first)
        #expect(result.title == "Playlist")
        let songs = try JSONSerialization.jsonObject(with: result.songs) as! [[String: Any]]
        #expect(songs.count == 2)
        try await client.download(result)
    }

    @Test func proxyCookieRoundTripPreservesHTTPSRequirement() throws {
        for secure in [false, true] {
            var properties: [HTTPCookiePropertyKey: Any] = [.name: "session", .value: "fixture", .domain: "127.0.0.1", .path: "/"]
            if secure { properties[.secure] = "TRUE" }
            let original = try #require(HTTPCookie(properties: properties))
            let encoded = try JSONEncoder().encode(DowntifyCookie(original))
            let restored = try #require(JSONDecoder().decode(DowntifyCookie.self, from: encoded).httpCookie)
            #expect(restored.isSecure == secure)
            #expect(restored.value == original.value)
        }
    }

    @Test func rejectsUnauthorizedAndInvalidConnections() async throws {
        let client = try client(token: "expired")
        await #expect(throws: DowntifyError.self) { try await client.search("Song") }
        #expect(throws: DowntifyError.self) { try DowntifyClient(url: "file:///tmp/music") }
        #expect(throws: DowntifyError.self) { try DowntifyClient(url: "https://user:secret@example.com") }
    }
}
