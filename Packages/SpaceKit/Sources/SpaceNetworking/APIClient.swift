import Foundation
import SpaceCore

/// Supplies the signed-in member's access token. Implemented by `SessionTokens`.
public protocol AccessTokenProvider: Sendable {
    func accessToken() async throws -> String
    /// Called when a service refused `token`. Returns a newer one, or throws `APIError.signInNeeded`.
    func replacement(forRefused token: String) async throws -> String
}

public enum HTTPMethod: String,
    Sendable { case get = "GET", post = "POST", put = "PUT", patch = "PATCH", delete = "DELETE" }

/// The only way the app talks to a backend. One per service.
public struct APIClient: Sendable {
    public let baseURL: URL
    private let transport: any HTTPTransport
    private let tokens: (any AccessTokenProvider)?
    private let cache: ResponseCache?

    /// Pass `tokens` only for a service that accepts them, and only while signed in.
    public init(
        baseURL: URL,
        transport: any HTTPTransport,
        tokens: (any AccessTokenProvider)? = nil,
        cache: ResponseCache? = nil
    ) {
        self.baseURL = baseURL
        self.transport = transport
        self.tokens = tokens
        self.cache = cache
    }

    /// Fetches, and remembers the answer for `cached`.
    public func get<Value: Decodable & Sendable>(
        _ path: String,
        query: [String: String] = [:],
        as _: Value.Type = Value.self
    ) async throws -> Value {
        let url = try address(path, query)
        let body = try await perform(.get, url, body: nil)
        let value = try decode(Value.self, from: body)
        await cache?.store(body, for: url)
        return value
    }

    /// The last answer to the same request, if there is one.
    public func cached<Value: Decodable & Sendable>(
        _ path: String,
        query: [String: String] = [:],
        as _: Value.Type = Value.self
    ) async -> Cached<Value>? {
        guard let url = try? address(path, query), let entry = await cache?.entry(for: url), let value = try? decode(
            Value.self,
            from: entry.body
        ) else { return nil }
        return Cached(value: value, savedAt: entry.savedAt)
    }

    /// Sends a change once. It is never repeated automatically, except after a refused token,
    /// because a refused request changed nothing.
    public func send<Value: Decodable & Sendable>(
        _ method: HTTPMethod,
        _ path: String,
        body: (any Encodable & Sendable)? = nil,
        as _: Value.Type = Value.self
    ) async throws -> Value {
        let data = try body.map { try Self.encoder.encode($0) }
        return try await decode(Value.self, from: perform(method, address(path, [:]), body: data))
    }

    public func send(_ method: HTTPMethod, _ path: String, body: (any Encodable & Sendable)? = nil) async throws {
        let data = try body.map { try Self.encoder.encode($0) }
        _ = try await perform(method, address(path, [:]), body: data)
    }

    public func download(_ path: String) async throws -> Data {
        try await perform(.get, address(path, [:]), body: nil, accept: "*/*")
    }

    private func perform(
        _ method: HTTPMethod,
        _ url: URL,
        body: Data?,
        accept: String = "application/json"
    ) async throws -> Data {
        var request = URLRequest(url: url)
        request.httpMethod = method.rawValue
        request.setValue(accept, forHTTPHeaderField: "Accept")
        if let body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }

        guard let tokens else { return try await result(of: request) }

        let token = try await tokens.accessToken()
        do {
            return try await result(of: request.authorized(with: token))
        } catch APIError.signInNeeded {
            let newer = try await tokens.replacement(forRefused: token)
            do {
                return try await result(of: request.authorized(with: newer))
            } catch APIError.signInNeeded {
                // A fresh token was refused too: this service does not accept this member.
                // Signing in again would not help, so do not ask for it.
                throw APIError.notAllowed
            }
        }
    }

    private func result(of request: URLRequest) async throws -> Data {
        let response: HTTPResponse
        do {
            response = try await transport.send(request)
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as URLError where error.code == .cancelled {
            throw CancellationError()
        } catch {
            throw APIError.wrap(error)
        }
        guard (200 ..< 300).contains(response.status) else { throw APIError.from(response) }
        return response.body
    }

    /// Only paths on this service. An absolute address from a response is refused.
    private func address(_ path: String, _ query: [String: String]) throws -> URL {
        guard path.hasPrefix("/"), !path.hasPrefix("//"),
              var parts = URLComponents(url: baseURL, resolvingAgainstBaseURL: false)
        else { throw APIError.notFound }
        let base = parts.path.hasSuffix("/") ? String(parts.path.dropLast()) : parts.path
        let pieces = path.split(separator: "?", maxSplits: 1).map(String.init)
        parts.percentEncodedPath = base + (pieces.first ?? "/")
        if pieces.count > 1 { parts.percentEncodedQuery = pieces[1] }
        if !query.isEmpty {
            parts.queryItems = query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        }
        guard let url = parts.url, url.host() == baseURL.host() else { throw APIError.notFound }
        return url
    }

    private func decode<Value: Decodable>(_: Value.Type, from data: Data) throws -> Value {
        do {
            return try Self.decoder.decode(Value.self, from: data)
        } catch {
            throw APIError.unreadable
        }
    }

    static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()

    public static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        decoder.dateDecodingStrategy = .custom { decoder in
            let text = try decoder.singleValueContainer().decode(String.self)
            if let date = try? Date(text, strategy: .iso8601) { return date }
            if let date = try? Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)) {
                return date
            }
            throw DecodingError.dataCorrupted(
                .init(codingPath: decoder.codingPath, debugDescription: "Not an ISO 8601 time")
            )
        }
        return decoder
    }()
}

public struct Cached<Value: Sendable>: Sendable {
    public let value: Value
    public let savedAt: Date

    public init(value: Value, savedAt: Date) {
        self.value = value
        self.savedAt = savedAt
    }
}

private extension URLRequest {
    func authorized(with token: String) -> URLRequest {
        var copy = self
        copy.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        return copy
    }
}
