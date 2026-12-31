import Foundation
import SpaceNetworking

/// Owns the session's tokens. Every caller goes through this one actor, and callers that need a
/// refresh at the same time share it, so a single-use refresh token is never spent twice.
public actor SessionTokens: AccessTokenProvider {
    private var session: Session?
    private var refresh: Task<Session, Error>?
    private let store: any SessionStore
    private let transport: any HTTPTransport
    private let now: @Sendable () -> Date
    private let onEnd: @Sendable () async -> Void

    /// `onEnd` runs once, when the identity provider says the session is over.
    public init(
        session: Session,
        store: any SessionStore,
        transport: any HTTPTransport,
        now: @escaping @Sendable () -> Date = { Date() },
        onEnd: @escaping @Sendable () async -> Void
    ) {
        self.session = session
        self.store = store
        self.transport = transport
        self.now = now
        self.onEnd = onEnd
    }

    public func accessToken() async throws -> String {
        guard let session else { throw APIError.signInNeeded }
        if session.expiresAt.timeIntervalSince(now()) > 30 { return session.accessToken }
        return try await refreshed().accessToken
    }

    public func replacement(forRefused token: String) async throws -> String {
        guard let session else { throw APIError.signInNeeded }
        // Another request may already have refreshed since `token` was sent.
        if session.accessToken != token { return session.accessToken }
        return try await refreshed().accessToken
    }

    /// Tells the identity provider the session is over, then forgets it. Local sign-out always
    /// succeeds, even without a network.
    public func signOut() async {
        refresh?.cancel()
        let ending = session
        session = nil
        try? store.clear()
        guard let ending, let endpoint = ending.revocationEndpoint, let token = ending.refreshToken else { return }
        _ = try? await transport.send(Self.form(endpoint, [
            "token": token, "token_type_hint": "refresh_token", "client_id": ending.clientID,
        ]))
    }

    private func refreshed() async throws -> Session {
        if let refresh { return try await refresh.value }
        guard let session, let refreshToken = session.refreshToken else {
            await end()
            throw APIError.signInNeeded
        }
        let task = Task { try await self.requestRefresh(of: session, with: refreshToken) }
        refresh = task
        defer { refresh = nil }
        return try await task.value
    }

    private func requestRefresh(of old: Session, with refreshToken: String) async throws -> Session {
        let response: HTTPResponse
        do {
            response = try await transport.send(Self.form(old.tokenEndpoint, [
                "grant_type": "refresh_token", "refresh_token": refreshToken, "client_id": old.clientID,
            ]))
        } catch {
            throw APIError.wrap(error)
        }
        // Signed out while the request was in flight: do not bring the session back.
        guard session != nil else { throw APIError.signInNeeded }

        // 400 and 401 are the provider refusing the grant. Anything else may be temporary.
        if [400, 401].contains(response.status) {
            await end()
            throw APIError.signInNeeded
        }
        guard response.status == 200 else { throw APIError.server(status: response.status) }
        guard let answer = try? JSONDecoder().decode(TokenAnswer.self, from: response.body) else {
            throw APIError.unreadable
        }

        var updated = old
        updated.accessToken = answer.access_token
        updated.refreshToken = answer.refresh_token ?? refreshToken
        updated.expiresAt = now().addingTimeInterval(answer.expires_in ?? 300)
        session = updated
        try? store.save(updated)
        return updated
    }

    private func end() async {
        guard session != nil else { return }
        session = nil
        try? store.clear()
        await onEnd()
    }

    private struct TokenAnswer: Decodable {
        let access_token: String
        let refresh_token: String?
        let expires_in: Double?
    }

    static func form(_ url: URL, _ fields: [String: String]) -> URLRequest {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        let body = fields.sorted { $0.key < $1.key }.map { field in
            "\(field.key)=\(field.value.addingPercentEncoding(withAllowedCharacters: allowed) ?? "")"
        }.joined(separator: "&")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = Data(body.utf8)
        return request
    }
}
