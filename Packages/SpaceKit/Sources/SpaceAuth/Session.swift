import Foundation

/// What a sign-in leaves behind. Stored only in the Keychain.
public struct Session: Codable, Sendable, Equatable {
    public var accessToken: String
    public var refreshToken: String?
    public var expiresAt: Date
    public let member: MemberIdentity
    public let clientID: String
    public let tokenEndpoint: URL
    public let revocationEndpoint: URL?

    public init(
        accessToken: String,
        refreshToken: String?,
        expiresAt: Date,
        member: MemberIdentity,
        clientID: String,
        tokenEndpoint: URL,
        revocationEndpoint: URL?
    ) {
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.expiresAt = expiresAt
        self.member = member
        self.clientID = clientID
        self.tokenEndpoint = tokenEndpoint
        self.revocationEndpoint = revocationEndpoint
    }
}

/// Who signed in, from the ID token. For display only: permissions come from the backends.
public struct MemberIdentity: Codable, Sendable, Equatable {
    public let subject: String
    public let name: String
    public let email: String?

    public init(subject: String, name: String, email: String?) {
        self.subject = subject
        self.name = name
        self.email = email
    }

    public init(claims: [String: Any], subject: String) {
        let names = ["name", "preferred_username", "nickname", "email"]
        let name = names.lazy.compactMap { claims[$0] as? String }.first { !$0.isEmpty }
        self.init(subject: subject, name: name ?? "Member", email: claims["email"] as? String)
    }
}

public protocol SessionStore: Sendable {
    func load() throws -> Session?
    func save(_ session: Session) throws
    func clear() throws
}
