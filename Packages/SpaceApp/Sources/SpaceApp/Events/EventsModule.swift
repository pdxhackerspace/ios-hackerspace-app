import SpaceCore
import SpaceNetworking
import SpaceServices
import SpaceUI
import SwiftUI

@MainActor
final class EventsModule: FeatureModule {
    let id = FeatureID.events
    let title = "Events"
    let symbol = "calendar"
    let service: EventsService
    let canRSVP: Bool
    let events: Loader<[EventItem]>

    init(service: EventsService, canRSVP: Bool, notifications: NotificationsModel) {
        self.service = service
        self.canRSVP = canRSVP
        events = Loader {
            await service.cachedUpcoming(now: Date())
        } fetch: {
            let list = try await service.upcoming(now: Date())
            await notifications.didLoad(events: list)
            return list
        }
    }

    func screen() -> AnyView { AnyView(EventsScreen(module: self)) }

    /// The next event that is going ahead.
    func homeCards() async throws -> [HomeCard] {
        await events.load()
        guard let list = events.value else { throw events.error ?? .offline }
        guard let next = list.first(where: { !$0.status.isOff }) else { return [] }
        let now = Date()
        let when = next.startsAt <= now ? "Happening now" : DateText().moment(next.startsAt, now: now)
        return [HomeCard(
            id: "event-\(next.id)", urgency: .information, symbol: "calendar", title: next.title,
            detail: [when, next.place].compactMap(\.self).joined(separator: "\n"), destination: .event(next.id)
        )]
    }
}

struct EventsScreen: View {
    let module: EventsModule

    var body: some View {
        LoadedContent(module.events) { events in
            if events.isEmpty {
                ContentUnavailableView(
                    "No upcoming events", systemImage: "calendar",
                    description: Text("Events appear here when they are announced.")
                )
            } else {
                List(days(events), id: \.day) { group in
                    TitledSection(DateText().relativeDay(group.day, now: Date())) {
                        ForEach(group.events) { event in
                            NavigationLink(value: Destination.event(event.id)) { EventRow(event: event) }
                        }
                    }
                }
                .readableWidth()
            }
        }
        .navigationTitle(module.title)
    }

    private func days(_ events: [EventItem]) -> [(day: Date, events: [EventItem])] {
        Dictionary(grouping: events) { Calendar.current.startOfDay(for: $0.startsAt) }
            .sorted { $0.key < $1.key }
            .map { (day: $0.key, events: $0.value) }
    }
}

private struct EventRow: View {
    let event: EventItem

    var body: some View {
        DetailRow(event.title, lines: [times, event.place]) {
            EventStatusLabel(event: event)
            if event.openTo == "members" { StatusLabel("Members only", symbol: "person.text.rectangle") }
            if event.rsvp?.mine == .going { StatusLabel("You are going", symbol: "checkmark.circle", tone: .good) }
        }
    }

    private var times: String {
        let text = DateText()
        return [event.startsAt, event.endsAt].compactMap { $0.map(text.time) }.joined(separator: " to ")
    }
}

struct EventStatusLabel: View {
    let event: EventItem

    var body: some View {
        switch event.status {
        case .cancelled: StatusLabel("Cancelled", symbol: "xmark.circle", tone: .actionNeeded)
        case .postponed: StatusLabel("Postponed", symbol: "clock.arrow.circlepath", tone: .soon)
        case .relocated: StatusLabel("Moved to a different place", symbol: "mappin.and.ellipse", tone: .soon)
        case .inProgress: StatusLabel("Happening now", symbol: "clock", tone: .good)
        case .scheduled, .unknown: EmptyView()
        }
    }
}

struct EventScreen: View {
    let id: Int
    let module: EventsModule
    @Environment(NotificationsModel.self) private var notifications
    @State private var action = ActionRunner()

    var body: some View {
        LoadedContent(module.events) { events in
            if let event = events.first(where: { $0.id == id }) {
                List {
                    ConfirmationSection(text: action.confirmation)
                    Section { facts(event) }
                    if module.canRSVP, let rsvp = event.rsvp { rsvpSection(event, rsvp) }
                    if !event.status.isOff, event.startsAt > Date() { reminderSection(event) }
                    if let details = event.details { TitledSection("About") { Text(details).textSelection(.enabled) } }
                    if let url = event.url { Section { WebLinkRow("Event page", url: url) } }
                }
                .readableWidth()
                .navigationTitle(event.title)
            } else {
                ProblemView(.notFound)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .problemAlert($action.problem)
    }

    @ViewBuilder private func facts(_ event: EventItem) -> some View {
        Text(event.title).font(.title2.bold()).accessibilityAddTraits(.isHeader)
        EventStatusLabel(event: event)
        if let text = event.statusText { Text(text) }
        LabeledFact("When", DateText().span(from: event.startsAt, to: event.endsAt, now: Date()))
        if let repeats = event.recurrence { LabeledFact("Repeats", repeats) }
        if let place = event.place { LabeledFact("Where", place) }
        LabeledFact("Who can come", event.openTo == "members" ? "Members only" : "Everyone")
        if !event.hosts.isEmpty { LabeledFact("Hosted by", event.hosts.formatted(.list(type: .and))) }
    }

    private func rsvpSection(_ event: EventItem, _ rsvp: EventItem.RSVP) -> some View {
        TitledSection("Your place") {
            if rsvp.mine == .going {
                StatusLabel("You are going", symbol: "checkmark.circle", tone: .good)
            } else if rsvp.mine == .waitlisted {
                StatusLabel("You are on the waiting list", symbol: "clock", tone: .soon)
            } else if let left = rsvp.spotsLeft {
                Text(left == 0 ? "No places left" : "^[\(left) place](inflect: true) left")
            }
            if rsvp.canRsvp == true {
                PrimaryButton("Book a place", isWorking: action.isWorking) {
                    change("Your place is booked.") { try await module.service.rsvp(to: event) }
                }
            } else if rsvp.canCancel == true {
                Button("Give up my place") {
                    change("Your place has been given up.") { try await module.service.cancelRSVP(to: event) }
                }
                .disabled(action.isWorking)
            }
        }
    }

    private func change(_ confirmation: String, _ work: @escaping () async throws -> Void) {
        Task {
            await action.run(confirmation, work)
            await module.events.load()
        }
    }

    private func reminderSection(_ event: EventItem) -> some View {
        TitledSection(
            footnote: notifications.isBlocked
                ? "Notifications for this app are turned off in the Settings app, so no reminder can be shown."
                : "You will also hear if this event moves or is cancelled."
        ) {
            Toggle("Remind me 1 hour before", isOn: Binding {
                notifications.reminders.includes(event.id)
            } set: { on in
                Task { await notifications.setReminder(on, for: event) }
            })
        }
    }
}

/// A small label above its value, which wraps well at large text sizes.
struct LabeledFact: View {
    let label: String
    let value: String

    init(_ label: String, _ value: String) {
        self.label = label
        self.value = value
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            Text(label).font(.subheadline).foregroundStyle(.quiet)
            Text(value)
        }
        .accessibilityElement(children: .combine)
    }
}
