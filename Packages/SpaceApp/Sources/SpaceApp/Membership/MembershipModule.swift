import SpaceCore
import SpaceNetworking
import SpaceServices
import SpaceUI
import SwiftUI

@MainActor
final class MembershipModule: FeatureModule {
    let id = FeatureID.membership
    let title = "Membership"
    let symbol = "person.text.rectangle"
    let service: MemberService
    let config: SpaceConfig
    let overview: Loader<Overview>
    let messages: Loader<[Message]>
    let parking: Loader<[ParkingNotice]>
    private let notifications: NotificationsModel

    struct Overview: Sendable {
        let membership: Membership?
        let announcements: [Announcement]
    }

    init(service: MemberService, config: SpaceConfig, notifications: NotificationsModel) {
        self.service = service
        self.config = config
        self.notifications = notifications
        let hasMembership = config.supportsMember(.membership)
        let hasAnnouncements = config.supportsMember(.announcements)
        overview = Loader {
            guard hasMembership, let saved = await service.cachedMembership() else { return nil }
            return Cached(value: Overview(membership: saved.value, announcements: []), savedAt: saved.savedAt)
        } fetch: {
            async let membership = hasMembership ? service.membership() : nil
            async let announcements = hasAnnouncements ? service.announcements() : []
            return try await Overview(membership: membership, announcements: announcements)
        }
        messages = Loader { await service.cachedMessages() } fetch: { try await service.messages() }
        parking = Loader { try await service.parkingNotices() }
    }

    func screen() -> AnyView { AnyView(MembershipScreen(module: self)) }

    func homeCards() async throws -> [HomeCard] {
        var cards: [HomeCard] = []
        if config.supportsMember(.membership) { cards += try await service.attention().map(\.card) }
        if config.supportsMember(.announcements) {
            let announcements = try await service.announcements()
            await notifications.didLoad(announcements: announcements)
            let recent = announcements.filter { $0.publishedAt > Date().addingTimeInterval(-7 * 86400) }
            cards += recent.map {
                HomeCard(
                    id: "announcement-\($0.id)", urgency: .soon, symbol: "megaphone", title: $0.title,
                    detail: $0.body, destination: .tab(.membership)
                )
            }
        }
        return cards
    }
}

struct MembershipScreen: View {
    let module: MembershipModule

    var body: some View {
        LoadedContent(module.overview) { overview in
            List {
                if let membership = overview.membership { standing(membership) }
                if module.config.supportsMember(.messages) || module.config.supportsMember(.parking) {
                    Section {
                        if module.config.supportsMember(.messages) {
                            NavigationLink("Messages", value: Destination.messages)
                        }
                        if module.config.supportsMember(.parking) {
                            NavigationLink("Project parking", value: Destination.parking)
                        }
                    }
                }
                if !overview.announcements.isEmpty {
                    TitledSection("Announcements") {
                        ForEach(overview.announcements) { item in
                            DetailRow(item.title, lines: [item.body, DateText().day(item.publishedAt, now: Date())])
                        }
                    }
                }
                if let membership = overview.membership { trainings(membership) }
            }
            .readableWidth()
        }
        .navigationTitle(module.title)
    }

    private func standing(_ membership: Membership) -> some View {
        Section {
            StatusLabel(
                membership.standingText,
                symbol: membership.hasAccess ? "checkmark.circle" : "info.circle",
                tone: membership.hasAccess ? .good : .neutral
            )
            .font(.headline)
            if let plan = membership.planName { LabeledFact("Plan", plan) }
            if let since = membership.memberSince { LabeledFact("Member since", DateText().day(since, now: Date())) }
            LabeledFact("Payments", membership.dues.text)
            if let url = membership.dues.payUrl { WebLinkRow("Open payments", url: url) }
        }
    }

    private func trainings(_ membership: Membership) -> some View {
        TitledSection("Your training") {
            if membership.trainings.elements.isEmpty { Text("No training is recorded yet.") }
            ForEach(membership.trainings.elements) { training in
                DetailRow(training.topic, lines: ["Trained \(DateText().day(training.trainedAt, now: Date()))"]) {
                    if training.paused { StatusLabel("Paused", symbol: "pause.circle", tone: .soon) }
                }
            }
        }
    }
}
