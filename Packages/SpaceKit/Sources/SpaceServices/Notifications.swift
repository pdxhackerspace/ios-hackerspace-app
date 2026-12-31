import Foundation
import SpaceCore

public enum NotificationCategory: String, Codable, CaseIterable, Sendable, Identifiable {
    case events, prints, announcements

    public var id: String { rawValue }
}

/// A notification to show. The same `id` replaces an earlier one about the same thing.
public struct PlannedNotification: Equatable, Sendable, Identifiable {
    public let id: String
    public let title: String
    public let body: String
    /// Nil means now.
    public let fireAt: Date?
    public let destination: Destination
}

/// Events the member asked to be reminded about. Kept on this device.
public struct EventReminders: Codable, Equatable, Sendable {
    public struct Saved: Codable, Equatable, Sendable {
        public var title: String
        public var startsAt: Date
    }

    public static let lead: TimeInterval = 60 * 60

    public private(set) var saved: [Int: Saved]

    public init(saved: [Int: Saved] = [:]) {
        self.saved = saved
    }

    public func includes(_ id: Int) -> Bool { saved[id] != nil }

    public mutating func add(_ event: EventItem) {
        saved[event.id] = Saved(title: event.title, startsAt: event.startsAt)
    }

    public mutating func remove(_ id: Int) { saved[id] = nil }

    public static func notificationID(_ id: Int) -> String { "event-\(id)" }

    /// Compares the saved reminders with the current list. Returns what to schedule, including a
    /// notice now for an event that moved or was called off. An event missing from the list keeps
    /// its reminder, because the list may be incomplete.
    public mutating func reconcile(with events: [EventItem], now: Date, text: DateText) -> [PlannedNotification] {
        let current = Dictionary(events.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var planned: [PlannedNotification] = []
        for (id, reminder) in saved.sorted(by: { $0.key < $1.key }) {
            if reminder.startsAt <= now, current[id].map({ $0.startsAt <= now }) ?? true {
                saved[id] = nil
                continue
            }
            if let event = current[id], event.status.isOff {
                saved[id] = nil
                planned.append(notice(id, event.title, event.status == .cancelled ? "Cancelled" : "Postponed"))
                continue
            }
            if let event = current[id], event.startsAt != reminder.startsAt {
                planned.append(notice(id, event.title, "New time: \(text.moment(event.startsAt, now: now))"))
            }
            if let event = current[id] { add(event) }
            guard let latest = saved[id] else { continue }
            let fireAt = latest.startsAt.addingTimeInterval(-Self.lead)
            guard fireAt > now else { continue }
            planned.append(PlannedNotification(
                id: Self.notificationID(id),
                title: latest.title,
                body: "Starts in 1 hour, at \(text.time(latest.startsAt)).",
                fireAt: fireAt,
                destination: .event(id)
            ))
        }
        return planned
    }

    private func notice(_ id: Int, _ title: String, _ body: String) -> PlannedNotification {
        PlannedNotification(id: "event-\(id)-change", title: title, body: body, fireAt: nil, destination: .event(id))
    }
}

/// Remembers the member's prints between checks, to notice when one finishes or needs them.
public struct PrintWatch: Codable, Equatable, Sendable {
    private var active: [Int: String]

    public init() { active = [:] }

    public mutating func update(with jobs: [PrintJob]) -> [PlannedNotification] {
        let planned = jobs.compactMap { job -> PlannedNotification? in
            guard let before = active[job.id], before != job.status.rawValue else { return nil }
            let printer = job.printer?.name ?? "The printer"
            let (title, body): (String, String)
            switch job.status {
            case .finished: (title, body) = ("Your print has finished", "\(printer) is ready for you to clear.")
            case .cancelled: (title, body) = ("Your print was stopped", "\(printer) stopped before it finished.")
            case .attention, .error: (title, body) = ("Your print needs you", "\(printer) has paused with a problem.")
            default: return nil
            }
            return PlannedNotification(
                id: "print-\(job.id)", title: title, body: body, fireAt: nil,
                destination: job.printer.map { .printer($0.id) } ?? .tab(.printers)
            )
        }
        active = Dictionary(
            jobs.filter(\.status.isActive).map { ($0.id, $0.status.rawValue) }, uniquingKeysWith: { $1 }
        )
        return planned
    }
}

/// Remembers which announcements this device has already told the member about.
public struct AnnouncementWatch: Codable, Equatable, Sendable {
    private var newest: Int?

    public init() {}

    /// The first check only records what is there, so turning this on does not send old news.
    public mutating func update(with announcements: [Announcement]) -> [PlannedNotification] {
        let previous = newest
        newest = max(announcements.map(\.id).max() ?? 0, previous ?? 0)
        guard let previous else { return [] }
        return announcements.filter { $0.id > previous }.sorted { $0.id < $1.id }.map {
            PlannedNotification(
                id: "announcement-\($0.id)", title: $0.title, body: "New announcement from the space.",
                fireAt: nil, destination: .tab(.membership)
            )
        }
    }
}
