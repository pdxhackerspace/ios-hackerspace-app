import Foundation

/// How much something matters to the member right now. Home shows the highest first.
public enum Urgency: Int, Comparable, Sendable {
    case information, soon, actionNeeded

    public static func < (lhs: Urgency, rhs: Urgency) -> Bool { lhs.rawValue < rhs.rawValue }
}

/// Places in the app that a card, notification or link can open.
public enum Destination: Hashable, Sendable {
    case event(Int)
    case printer(Int)
    case messages
    case parking
    case tab(FeatureID)

    /// `scheme:/event/12`, `scheme:/printer/3`, `scheme:/messages`, `scheme:/events`
    public init?(url: URL) {
        let parts = url.path().split(separator: "/").map(String.init)
        self.init(parts: parts)
    }

    public init?(path: String) {
        self.init(parts: path.split(separator: "/").map(String.init))
    }

    private init?(parts: [String]) {
        switch (parts.first, parts.dropFirst().first.flatMap(Int.init)) {
        case let ("event", id?): self = .event(id)
        case let ("printer", id?): self = .printer(id)
        case ("messages", _): self = .messages
        case ("parking", _): self = .parking
        case let (name?, nil): guard let tab = FeatureID(rawValue: name) else { return nil }
            self = .tab(tab)
        default: return nil
        }
    }

    public var path: String {
        switch self {
        case let .event(id): "/event/\(id)"
        case let .printer(id): "/printer/\(id)"
        case .messages: "/messages"
        case .parking: "/parking"
        case let .tab(feature): "/\(feature.rawValue)"
        }
    }

    public var feature: FeatureID {
        switch self {
        case .event: .events
        case .printer: .printers
        case .messages, .parking: .membership
        case let .tab(feature): feature
        }
    }
}

/// One thing the member may want to know, shown on Home.
public struct HomeCard: Identifiable, Sendable, Equatable {
    public let id: String
    public let urgency: Urgency
    public let symbol: String
    public let title: String
    public let detail: String
    public let destination: Destination?

    public init(
        id: String,
        urgency: Urgency,
        symbol: String,
        title: String,
        detail: String,
        destination: Destination? = nil
    ) {
        self.id = id
        self.urgency = urgency
        self.symbol = symbol
        self.title = title
        self.detail = detail
        self.destination = destination
    }

    /// Most urgent first. Cards of equal urgency keep the order their features gave them.
    public static func ordered(_ cards: [HomeCard]) -> [HomeCard] {
        cards.enumerated()
            .sorted { ($0.element.urgency, $1.offset) > ($1.element.urgency, $0.offset) }
            .map(\.element)
    }
}
