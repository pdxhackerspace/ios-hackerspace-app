import Foundation
@testable import SpaceAuth
@testable import SpaceNetworking

/// Answers requests from a closure and records them.
actor FakeServer: HTTPTransport {
    private(set) var requests: [URLRequest] = []
    private let answer: @Sendable (URLRequest, Int) async throws -> HTTPResponse

    init(_ answer: @escaping @Sendable (URLRequest, Int) async throws -> HTTPResponse) {
        self.answer = answer
    }

    func send(_ request: URLRequest) async throws -> HTTPResponse {
        requests.append(request)
        return try await answer(request, requests.count)
    }
}

final class MemoryStore: SessionStore, @unchecked Sendable { // Guarded by `lock`.
    private let lock = NSLock()
    private var session: Session?
    func load() throws -> Session? { lock.withLock { session } }
    func save(_ session: Session) throws { lock.withLock { self.session = session } }
    func clear() throws { lock.withLock { session = nil } }
}

func json(_ text: String, status: Int = 200, headers: [String: String] = [:]) -> HTTPResponse {
    HTTPResponse(status: status, headers: headers, body: Data(text.utf8))
}

let site = URL(string: "https://service.example.org")!
let start = Date(timeIntervalSince1970: 1_798_790_400) // 2027-01-01 08:00 UTC

func makeSession(expiresIn seconds: TimeInterval = 600, refresh: String? = "r1") -> Session {
    Session(
        accessToken: "a1", refreshToken: refresh, expiresAt: start.addingTimeInterval(seconds),
        member: MemberIdentity(subject: "s", name: "Ada", email: nil), clientID: "app",
        tokenEndpoint: URL(string: "https://auth.example.org/token")!,
        revocationEndpoint: URL(string: "https://auth.example.org/revoke")!
    )
}
