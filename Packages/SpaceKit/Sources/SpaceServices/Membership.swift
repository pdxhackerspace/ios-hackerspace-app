import Foundation
import SpaceCore
import SpaceNetworking

/// member-zone wraps every answer in `data`.
struct DataBox<Value: Decodable & Sendable>: Decodable, Sendable { let data: Value }

/// Proposed in docs/api-requests/member-zone.md.
public struct Membership: Decodable, Sendable, Equatable {
    public struct Dues: Decodable, Sendable, Equatable {
        public let text: String
        public let actionNeeded: Bool
        public let payUrl: URL?
    }

    public struct Training: Decodable, Sendable, Equatable, Identifiable {
        public let id: Int
        public let topic: String
        public let trainedAt: Date
        public let paused: Bool
    }

    public let standingText: String
    public let hasAccess: Bool
    public let memberSince: Date?
    public let planName: String?
    public let dues: Dues
    public let trainings: LossyArray<Training>

    public static func == (lhs: Membership, rhs: Membership) -> Bool {
        lhs.standingText == rhs.standingText && lhs.hasAccess == rhs.hasAccess && lhs.memberSince == rhs.memberSince
            && lhs.planName == rhs.planName && lhs.dues == rhs.dues
            && lhs.trainings.elements == rhs.trainings.elements
    }
}

/// Something Member Zone says needs the member. Proposed in docs/api-requests/member-zone.md.
public struct AttentionItem: Decodable, Sendable, Equatable, Identifiable {
    public enum Tier: String, OpenEnum { case urgent, important, housekeeping, unknown }

    public let id: String
    public let tier: Tier
    public let title: String
    public let detail: String

    public var card: HomeCard {
        let (symbol, destination): (String, Destination) = switch id {
        case "unread_messages": ("envelope", .messages)
        case "parking_notices": ("shippingbox", .parking)
        default: ("person.text.rectangle", .tab(.membership))
        }
        return HomeCard(
            id: "attention-\(id)",
            urgency: tier == .urgent ? .actionNeeded : .soon,
            symbol: symbol,
            title: title,
            detail: detail,
            destination: destination
        )
    }
}

public struct ParkingNotice: Decodable, Sendable, Equatable, Identifiable {
    public enum Kind: String, OpenEnum { case permit, ticket, unknown }
    public enum Status: String, OpenEnum { case active, expired, cleared, unknown }

    public let id: Int
    public let noticeType: Kind
    public let status: Status
    public let description: String?
    public let location: String?
    public let locationDetail: String?
    public let expiresAt: Date
    public let requiresAdminClearance: Bool
    public let clearanceRequestedAt: Date?

    /// The contract lets members change permits, not tickets.
    public var canExtend: Bool { noticeType == .permit && status != .cleared }
}

public struct SharedDocument: Decodable, Sendable, Equatable, Identifiable {
    public let id: Int
    public let title: String
    public let topics: [String]?
    public let filename: String
    public let byteSize: Int?
    public let downloadPath: String
}

public struct Announcement: Decodable, Sendable, Equatable, Identifiable {
    public let id: Int
    public let title: String
    public let body: String
    public let publishedAt: Date
}

public struct Message: Decodable, Sendable, Equatable, Identifiable {
    public struct Sender: Decodable, Sendable, Equatable { public let id: Int; public let name: String }

    public let id: Int
    public let subject: String
    public let body: String
    public let sender: Sender
    public let sentAt: Date
    public let readAt: Date?
}

/// A person or group a member can write to about something, such as "Laser cutter trainers".
public struct Contact: Decodable, Sendable, Equatable, Identifiable, Hashable {
    public let id: String
    public let title: String
    public let detail: String?
}

public struct MemberService: Sendable {
    private struct ExpiryBody: Encodable { let expiresAt: Date }
    private struct NewMessageBody: Encodable { let contactId: String; let subject: String; let body: String }
    private struct ReplyBody: Encodable { let inReplyToId: Int; let body: String }
    private struct DeviceBody: Encodable { let token: String; let platform: String; let environment: String }

    struct PermitBody: Encodable {
        let description: String
        let location: String
        let expiresAt: Date
    }

    /// Members may give themselves a permit for at most two weeks.
    public static let longestPermit: TimeInterval = 14 * 24 * 60 * 60

    private let client: APIClient

    public init(client: APIClient) {
        self.client = client
    }

    // MARK: Membership

    public func membership() async throws -> Membership { try await one("/api/v1/me/membership") }
    public func cachedMembership() async -> Cached<Membership>? {
        guard let saved = await client.cached("/api/v1/me/membership", as: DataBox<Membership>.self) else { return nil }
        return Cached(value: saved.value.data, savedAt: saved.savedAt)
    }

    public func attention() async throws -> [AttentionItem] { try await list("/api/v1/me/attention") }

    // MARK: Parking

    public func parkingNotices() async throws -> [ParkingNotice] {
        try await list("/api/v1/me/parking/notices", query: ["per_page": "100"]).filter { $0.status != .cleared }
    }

    public func createPermit(description: String, location: String, until: Date) async throws {
        try await client.send(.post, "/api/v1/me/parking/notices", body: PermitBody(
            description: description, location: location, expiresAt: until
        ))
    }

    public func extend(_ notice: ParkingNotice, until: Date) async throws {
        try await client.send(.patch, "/api/v1/me/parking/notices/\(notice.id)", body: ExpiryBody(expiresAt: until))
    }

    /// Closes the notice, or asks staff to when only they may.
    public func close(_ notice: ParkingNotice) async throws {
        let action = notice.requiresAdminClearance ? "request_clearance" : "close"
        try await client.send(.post, "/api/v1/me/parking/notices/\(notice.id)/\(action)")
    }

    // MARK: Documents and announcements

    public func documents() async throws -> [SharedDocument] { try await list("/api/v1/documents") }
    public func cachedDocuments() async -> Cached<[SharedDocument]>? { await cachedList("/api/v1/documents") }
    public func download(_ document: SharedDocument) async throws -> Data {
        try await client.download(document.downloadPath)
    }

    public func announcements() async throws -> [Announcement] { try await list("/api/v1/announcements") }

    // MARK: Messages

    public func messages() async throws -> [Message] { try await list("/api/v1/me/messages") }
    public func cachedMessages() async -> Cached<[Message]>? { await cachedList("/api/v1/me/messages") }
    public func contacts() async throws -> [Contact] { try await list("/api/v1/me/contacts") }

    public func markRead(_ message: Message) async throws {
        try await client.send(.post, "/api/v1/me/messages/\(message.id)/read")
    }

    public func send(to contact: Contact, subject: String, body: String) async throws {
        try await client.send(.post, "/api/v1/me/messages", body: NewMessageBody(
            contactId: contact.id, subject: subject, body: body
        ))
    }

    public func reply(to message: Message, body: String) async throws {
        try await client.send(.post, "/api/v1/me/messages", body: ReplyBody(inReplyToId: message.id, body: body))
    }

    // MARK: Push

    /// `token` is the device token as hexadecimal text.
    public func registerDevice(token: String, sandbox: Bool) async throws {
        try await client.send(.post, "/api/v1/me/devices", body: DeviceBody(
            token: token, platform: "ios", environment: sandbox ? "sandbox" : "production"
        ))
    }

    public func forgetDevice(token: String) async throws {
        try await client.send(.delete, "/api/v1/me/devices", body: ["token": token])
    }

    private func one<Value: Decodable & Sendable>(_ path: String) async throws -> Value {
        try await client.get(path, as: DataBox<Value>.self).data
    }

    private func list<Row: Decodable & Sendable>(_ path: String, query: [String: String] = [:]) async throws -> [Row] {
        try await client.get(path, query: query, as: DataBox<LossyArray<Row>>.self).data.elements
    }

    private func cachedList<Row: Decodable & Sendable>(_ path: String) async -> Cached<[Row]>? {
        guard let saved = await client.cached(path, as: DataBox<LossyArray<Row>>.self) else { return nil }
        return Cached(value: saved.value.data.elements, savedAt: saved.savedAt)
    }
}
