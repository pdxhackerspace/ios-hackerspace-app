import Foundation
import SpaceCore
import SpaceNetworking

public struct EventItem: Identifiable, Sendable, Equatable {
    public enum Status: String, OpenEnum {
        case scheduled
        case inProgress = "in_progress"
        case cancelled, postponed, relocated, unknown

        public var isOff: Bool { self == .cancelled || self == .postponed }
    }

    public struct RSVP: Decodable, Sendable, Equatable {
        public enum Mine: String, OpenEnum { case going, waitlisted, unknown }

        public let enabled: Bool
        public let requirement: String?
        public let capacity: Int?
        public let spotsLeft: Int?
        public let mine: Mine?
        public let canRsvp: Bool?
        public let canCancel: Bool?
    }

    public let id: Int
    public let title: String
    public let startsAt: Date
    public let endsAt: Date?
    public let status: Status
    /// Why it was cancelled, or the new time or place.
    public let statusText: String?
    public let place: String?
    /// "public" or "members"
    public let openTo: String?
    public let hosts: [String]
    public let recurrence: String?
    public let details: String?
    public let url: URL?
    public let rsvp: RSVP?

    public func hasEnded(by now: Date) -> Bool { (endsAt ?? startsAt.addingTimeInterval(3600)) <= now }
}

public struct EventsService: Sendable {
    public enum Source: Sendable { case publicFeed, member }

    private let client: APIClient
    private let source: Source

    public init(client: APIClient, source: Source) {
        self.client = client
        self.source = source
    }

    public func upcoming(now: Date) async throws -> [EventItem] {
        switch source {
        case .publicFeed:
            try await tidy(client.get("/events.json", as: PublicEventFeed.self).items(on: client.baseURL), now)
        case .member:
            try await tidy(client.get(Self.memberPath, query: Self.memberQuery, as: MemberEventList.self).items, now)
        }
    }

    public func cachedUpcoming(now: Date) async -> Cached<[EventItem]>? {
        switch source {
        case .publicFeed:
            guard let saved = await client.cached("/events.json", as: PublicEventFeed.self) else { return nil }
            return Cached(value: tidy(saved.value.items(on: client.baseURL), now), savedAt: saved.savedAt)
        case .member:
            guard let saved = await client.cached(Self.memberPath, query: Self.memberQuery, as: MemberEventList.self)
            else { return nil }
            return Cached(value: tidy(saved.value.items, now), savedAt: saved.savedAt)
        }
    }

    public func rsvp(to event: EventItem) async throws {
        try await client.send(.post, "\(Self.memberPath)/\(event.id)/rsvp")
    }

    public func cancelRSVP(to event: EventItem) async throws {
        try await client.send(.delete, "\(Self.memberPath)/\(event.id)/rsvp")
    }

    private static let memberPath = "/api/v1/occurrences"
    private static let memberQuery = ["limit": "100"]

    private func tidy(_ events: [EventItem], _ now: Date) -> [EventItem] {
        events.filter { !$0.hasEnded(by: now) }.sorted { ($0.startsAt, $0.id) < ($1.startsAt, $1.id) }
    }
}

/// event-manager's `GET /events.json`, which needs no sign-in.
struct PublicEventFeed: Decodable, Sendable {
    struct Place: Decodable { let name: String? }

    struct Series: Decodable {
        let title: String
        let description: String?
        let hosts: [String]?
        let location: Place?
    }

    struct Row: Decodable {
        let id: Int
        let slug: String
        let occursAt: Date
        let duration: Int?
        let isCancelled: Bool?
        let isPostponed: Bool?
        let inProgress: Bool?
        let postponedUntil: Date?
        let openTo: String?
        let event: Series
        let location: Place?
        let description: String?
    }

    let occurrences: LossyArray<Row>

    func items(on site: URL) -> [EventItem] {
        // Without an audience, the row stands for an event this person may not see.
        occurrences.elements.filter { $0.openTo != nil }.map { row in
            EventItem(
                id: row.id,
                title: row.event.title,
                startsAt: row.occursAt,
                endsAt: row.duration.map { row.occursAt.addingTimeInterval(Double($0) * 60) },
                status: status(of: row),
                statusText: nil,
                place: row.location?.name ?? row.event.location?.name,
                openTo: row.openTo,
                hosts: row.event.hosts ?? [],
                recurrence: nil,
                details: row.description?.nonEmpty ?? row.event.description?.nonEmpty,
                url: site.appending(path: "occurrences").appending(path: row.slug),
                rsvp: nil
            )
        }
    }

    private func status(of row: Row) -> EventItem.Status {
        if row.isCancelled == true { return .cancelled }
        if row.isPostponed == true { return .postponed }
        return row.inProgress == true ? .inProgress : .scheduled
    }
}

/// event-manager's `GET /api/v1/occurrences`, with the additions in docs/api-requests/event-manager.md.
struct MemberEventList: Decodable, Sendable {
    struct Row: Decodable {
        let id: Int
        let title: String
        let startsAt: Date
        let endsAt: Date?
        let status: EventItem.Status
        let statusText: String?
        let location: String?
        let openTo: String?
        let hosts: [String]?
        let recurrenceText: String?
        let description: String?
        let url: String?
        let rsvp: EventItem.RSVP?
    }

    let occurrences: LossyArray<Row>

    var items: [EventItem] {
        occurrences.elements.filter { $0.openTo != nil }.map { row in
            EventItem(
                id: row.id,
                title: row.title,
                startsAt: row.startsAt,
                endsAt: row.endsAt,
                status: row.status,
                statusText: row.statusText,
                place: row.location,
                openTo: row.openTo,
                hosts: row.hosts ?? [],
                recurrence: row.recurrenceText,
                details: row.description?.nonEmpty,
                url: row.url.flatMap(URL.init(string:)),
                rsvp: row.rsvp
            )
        }
    }
}

extension String {
    var nonEmpty: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "\r\n", with: "\n")
        return trimmed.isEmpty ? nil : trimmed
    }
}
