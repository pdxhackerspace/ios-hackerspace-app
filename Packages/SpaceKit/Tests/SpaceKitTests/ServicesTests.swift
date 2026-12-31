import Foundation
@testable import SpaceCore
@testable import SpaceNetworking
@testable import SpaceServices
import Testing

/// Runs every service against the fixtures, which mirror the published and proposed contracts.
struct ServicesTests {
    private let client = APIClient(baseURL: site, transport: SampleBackend(now: start))

    @Test func publicEventsHideMaskedRowsAndSurviveABadOne() async throws {
        let events = try await EventsService(client: client, source: .publicFeed).upcoming(now: start)
        #expect(events.map(\.title) == ["Open House", "Laser cutter training", "Electronics night", "Board meeting"])
        #expect(events[0].endsAt == events[0].startsAt.addingTimeInterval(180 * 60))
        #expect(events[0].url?.absoluteString == "https://service.example.org/occurrences/open-house")
    }

    @Test func pastEventsAreLeftOut() async throws {
        let later = start.addingTimeInterval(4 * 86400)
        let events = try await EventsService(client: client, source: .publicFeed).upcoming(now: later)
        #expect(events.map(\.title) == ["Electronics night", "Board meeting"])
    }

    @Test func rsvpAndCancel() async throws {
        let service = EventsService(client: client, source: .member)
        let class1 = try #require(try await service.upcoming(now: start).first { $0.rsvp != nil })
        try await service.rsvp(to: class1)
        #expect(try await service.upcoming(now: start).first { $0.id == class1.id }?.rsvp?.mine == .going)
        try await service.cancelRSVP(to: class1)
        #expect(try await service.upcoming(now: start).first { $0.id == class1.id }?.rsvp?.mine == nil)
    }

    @Test func printersSayWhatSomeoneWalkingUpNeeds() async throws {
        let printers = try await PrintersService(client: client).printers()
        #expect(printers.map(\.summary) == [.busy, .needsClearing, .available, .outOfService])
    }

    @Test func claimThenClear() async throws {
        let service = PrintersService(client: client)
        let job = try #require(try await service.printers()[1].job)
        #expect(try await service.claim(job, isPrivate: true).actions.canReleaseClaim)
        #expect(try await service.myJobs().contains { $0.id == job.id })
        #expect(try await service.clear(job, failure: nil).clearance?.outcome == "success")
        #expect(try await service.printers()[1].summary == .available)
        _ = try await service.clearOptions()
    }

    @Test func requestBodiesUseTheContractsNames() throws {
        let body = PrintersService.ClearanceBody(outcome: "failed", failureReason: "other", failureDetail: "x")
        #expect(try String(decoding: APIClient.encoder.encode(body), as: UTF8.self)
            .contains(#""failure_reason":"other""#))
        let permit = MemberService.PermitBody(description: "d", location: "l", expiresAt: start)
        #expect(try String(decoding: APIClient.encoder.encode(permit), as: UTF8.self)
            .contains(#""expires_at":"2027-01-01T08:00:00Z""#))
    }

    @Test func memberAnswersAllDecode() async throws {
        let service = MemberService(client: client)
        #expect(try await service.membership().trainings.elements.count == 2)
        #expect(try await service.attention().map(\.card.destination) == [.tab(.membership), .messages])
        #expect(try await service.contacts().count == 3)
        #expect(try await service.announcements().count == 1)
        let document = try #require(try await service.documents().first)
        #expect(try await service.download(document).starts(with: Data("%PDF".utf8)))
        let message = try #require(try await service.messages().first)
        #expect(message.readAt == nil)
        try await service.markRead(message)
        #expect(try await service.messages().first?.readAt != nil)
    }

    @Test func parkingPermitLifecycle() async throws {
        let service = MemberService(client: client)
        try await service.createPermit(description: "Kayak", location: "Yard", until: start.addingTimeInterval(86400))
        let created = try #require(try await service.parkingNotices().last)
        #expect(created.description == "Kayak")
        try await service.extend(created, until: start.addingTimeInterval(2 * 86400))
        #expect(try await service.parkingNotices().last?.expiresAt == start.addingTimeInterval(2 * 86400))
        try await service.close(created)
        #expect(try await service.parkingNotices().count == 1)
    }

    @Test func unknownStatusesDoNotFail() throws {
        #expect(try JSONDecoder().decode([PrintJob.Status].self, from: Data(#"["printing", "levitating"]"#.utf8))
            == [.printing, .unknown])
    }
}

struct NotificationTests {
    private let text = DateText(calendar: Calendar(identifier: .gregorian), locale: Locale(identifier: "en_US"))

    private func event(_ hours: Double, _ status: EventItem.Status = .scheduled) -> EventItem {
        EventItem(
            id: 1, title: "Class", startsAt: start.addingTimeInterval(hours * 3600), endsAt: nil, status: status,
            statusText: nil, place: nil, openTo: "public", hosts: [], recurrence: nil, details: nil, url: nil, rsvp: nil
        )
    }

    private func reminders(_ event: EventItem) -> EventReminders {
        var reminders = EventReminders()
        reminders.add(event)
        return reminders
    }

    @Test func remindsAnHourBefore() {
        var saved = reminders(event(5))
        let planned = saved.reconcile(with: [event(5)], now: start, text: text)
        #expect(planned.map(\.fireAt) == [start.addingTimeInterval(4 * 3600)])
    }

    @Test func tellsAboutAMoveOnceAndReschedules() {
        var saved = reminders(event(5))
        #expect(saved.reconcile(with: [event(8)], now: start, text: text).map(\.id) == ["event-1-change", "event-1"])
        #expect(saved.reconcile(with: [event(8)], now: start, text: text).map(\.id) == ["event-1"])
    }

    @Test func aCancelledEventIsMentionedOnceAndForgotten() {
        var saved = reminders(event(5))
        #expect(saved.reconcile(with: [event(5, .cancelled)], now: start, text: text).map(\.body) == ["Cancelled"])
        #expect(!saved.includes(1))
    }

    @Test func anEventMissingFromTheListKeepsItsReminder() {
        var saved = reminders(event(5))
        #expect(saved.reconcile(with: [], now: start, text: text).count == 1)
        #expect(saved.reconcile(with: [], now: start.addingTimeInterval(6 * 3600), text: text).isEmpty)
        #expect(!saved.includes(1))
    }

    @Test func printsNotifyOnlyWhenTheyChange() async throws {
        let service = PrintersService(client: APIClient(baseURL: site, transport: SampleBackend(now: start)))
        let jobs = try await service.myJobs()
        var watch = PrintWatch()
        #expect(watch.update(with: jobs).isEmpty) // The first look sends nothing.
        #expect(watch.update(with: jobs).isEmpty)
        let printing = try #require(jobs.first { $0.status == .printing })
        _ = try await service.clear(printing, failure: ("other", "x"))
        let changed = try await service.myJobs()
        #expect(watch.update(with: changed).map(\.id) == ["print-415"])
        #expect(watch.update(with: changed).isEmpty)
    }

    @Test func oldAnnouncementsAreNotNews() {
        func item(_ id: Int) -> Announcement { Announcement(id: id, title: "T", body: "B", publishedAt: start) }
        var watch = AnnouncementWatch()
        #expect(watch.update(with: [item(3)]).isEmpty)
        #expect(watch.update(with: [item(4), item(3)]).map(\.id) == ["announcement-4"])
        #expect(watch.update(with: []).isEmpty)
        #expect(watch.update(with: [item(4)]).isEmpty)
    }
}
