import Foundation
@testable import SpaceAuth
@testable import SpaceNetworking
import Testing

private struct Thing: Decodable, Equatable { let itemName: String }

struct APIClientTests {
    private func failure(_ response: HTTPResponse) async -> APIError? {
        let client = APIClient(baseURL: site, transport: FakeServer { _, _ in response })
        do { _ = try await client.get("/x", as: Thing.self); return nil } catch { return error as? APIError }
    }

    @Test func statusesBecomeErrors() async {
        #expect(await failure(json("{}", status: 403)) == .notAllowed)
        #expect(await failure(json("{}", status: 409)) == .conflict)
        #expect(await failure(json("<html>", status: 502)) == .server(status: 502))
        #expect(await failure(json("not json")) == .unreadable)
        #expect(await failure(json("{}", status: 429, headers: ["Retry-After": "90"])) == .rateLimited(retryAfter: 90))
        let invalid = json("""
        {"error": {"code": "validation_failed", "message": "No", "details": {"fields": {"expires_at": ["is too late"]}}}}
        """, status: 422)
        #expect(await failure(invalid) == .invalid(message: "No", fields: ["expires_at": ["is too late"]]))
        #expect(await failure(invalid)?.advice == "is too late")
    }

    @Test func retriesOnceWithANewTokenAndKeepsTheBody() async throws {
        let server = FakeServer { request, _ in
            if request.url?.path() == "/token" { return json(#"{"access_token": "a2", "expires_in": 600}"#) }
            let fresh = request.value(forHTTPHeaderField: "Authorization") == "Bearer a2"
            return fresh ? json(#"{"item_name": "n"}"#) : json("{}", status: 401)
        }
        let tokens = SessionTokens(
            session: makeSession(),
            store: MemoryStore(),
            transport: server,
            now: { start },
            onEnd: {}
        )
        let client = APIClient(baseURL: site, transport: server, tokens: tokens)
        let thing: Thing = try await client.send(.post, "/things", body: ["a": 1])
        #expect(thing == Thing(itemName: "n"))
        let requests = await server.requests
        #expect(requests.count == 3)
        #expect(requests[0].httpBody == requests[2].httpBody)
    }

    @Test func aServiceThatRefusesFreshTokensDoesNotEndTheSession() async {
        let server = FakeServer { request, _ in
            request.url?.path() == "/token"
                ? json(#"{"access_token": "a2", "expires_in": 600}"#) : json("{}", status: 401)
        }
        let tokens = SessionTokens(
            session: makeSession(),
            store: MemoryStore(),
            transport: server,
            now: { start },
            onEnd: {}
        )
        let client = APIClient(baseURL: site, transport: server, tokens: tokens)
        await #expect(throws: APIError.notAllowed) { try await client.send(.post, "/x") }
        #expect(await (try? tokens.accessToken()) == "a2")
    }

    @Test func pathsCannotLeaveTheService() async {
        let server = FakeServer { _, _ in json("{}") }
        let client = APIClient(baseURL: site, transport: server)
        for path in ["https://evil.example.com/x", "//evil.example.com/x"] {
            await #expect(throws: APIError.notFound) { _ = try await client.download(path) }
        }
        #expect(await server.requests.isEmpty)
    }

    @Test func remembersTheLastGoodAnswer() async throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        let cache = ResponseCache(folder: folder)
        let server = FakeServer { _, count in
            if count > 1 { throw URLError(.notConnectedToInternet) }
            return json(#"{"item_name": "n"}"#)
        }
        let client = APIClient(baseURL: site, transport: server, cache: cache)
        _ = try await client.get("/x", as: Thing.self)
        await #expect(throws: APIError.offline) { _ = try await client.get("/x", as: Thing.self) }
        #expect(await client.cached("/x", as: Thing.self)?.value == Thing(itemName: "n"))
        #expect(await client.cached("/x", query: ["a": "1"], as: Thing.self) == nil)
        await cache.removeAll()
        #expect(await client.cached("/x", as: Thing.self) == nil)
    }

    @Test func readsTimesWithOffsetsAndFractions() throws {
        let times = try APIClient.decoder.decode([Date].self, from: Data("""
        ["2027-01-01T00:00:00-08:00", "2027-01-01T08:00:00Z", "2027-01-01T08:00:00.000Z"]
        """.utf8))
        #expect(times == [start, start, start])
    }
}

struct SessionTokensTests {
    @Test func manyCallersShareOneRefresh() async throws {
        let server = FakeServer { _, count in
            try await Task.sleep(for: .milliseconds(30))
            return json(#"{"access_token": "new\#(count)", "refresh_token": "r2", "expires_in": 600}"#)
        }
        let store = MemoryStore()
        let tokens = SessionTokens(
            session: makeSession(expiresIn: 5),
            store: store,
            transport: server,
            now: { start },
            onEnd: {}
        )
        let answers = try await withThrowingTaskGroup(of: String.self) { group in
            for _ in 0 ..< 10 { group.addTask { try await tokens.accessToken() } }
            return try await group.reduce(into: Set<String>()) { $0.insert($1) }
        }
        #expect(answers == ["new1"])
        #expect(await server.requests.count == 1)
        #expect(try store.load()?.refreshToken == "r2")
    }

    @Test func aRefusedRefreshEndsTheSessionOnce() async throws {
        let store = MemoryStore()
        try store.save(makeSession())
        let ended = Counter()
        let server = FakeServer { _, _ in json(#"{"error": "invalid_grant"}"#, status: 400) }
        let tokens = SessionTokens(
            session: makeSession(expiresIn: 0), store: store, transport: server, now: { start },
            onEnd: { await ended.increase() }
        )
        for _ in 0 ..< 2 {
            await #expect(throws: APIError.signInNeeded) { try await tokens.accessToken() }
        }
        #expect(await ended.value == 1)
        #expect(try store.load() == nil)
    }

    @Test func aNetworkFailureKeepsTheSession() async throws {
        let store = MemoryStore()
        try store.save(makeSession())
        let server = FakeServer { _, count in
            if count == 1 { throw URLError(.timedOut) }
            return count == 2 ? json("", status: 503) : json(#"{"access_token": "a2"}"#)
        }
        let tokens = SessionTokens(
            session: makeSession(expiresIn: 0), store: store, transport: server, now: { start },
            onEnd: { Issue.record("The session ended") }
        )
        await #expect(throws: APIError.offline) { try await tokens.accessToken() }
        await #expect(throws: APIError.server(status: 503)) { try await tokens.accessToken() }
        #expect(try await tokens.accessToken() == "a2")
        #expect(try store.load()?.refreshToken == "r1") // Kept when the provider sends no new one.
    }

    @Test func signOutForgetsLocallyEvenOffline() async throws {
        let store = MemoryStore()
        try store.save(makeSession())
        let server = FakeServer { _, _ in throw URLError(.notConnectedToInternet) }
        let tokens = SessionTokens(session: makeSession(), store: store, transport: server, now: { start }, onEnd: {})
        await tokens.signOut()
        #expect(try store.load() == nil)
        await #expect(throws: APIError.signInNeeded) { try await tokens.accessToken() }
        let body = await server.requests.first?.httpBody.map { String(decoding: $0, as: UTF8.self) }
        #expect(body == "client_id=app&token=r1&token_type_hint=refresh_token")
    }
}

actor Counter {
    private(set) var value = 0
    func increase() { value += 1 }
}
