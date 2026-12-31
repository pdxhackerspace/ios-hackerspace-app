import ActivityKit
import SpaceCore
import SpaceNetworking
import SpaceServices
import SwiftUI
import WidgetKit

@main
struct MemberWidgets: WidgetBundle {
    var body: some Widget {
        NextEventWidget()
        PrintActivityWidget()
    }
}

/// `scheme:/event/12`, which the app opens.
private func link(to destination: Destination) -> URL? {
    guard let scheme = Bundle.main.object(forInfoDictionaryKey: "BrandURLScheme") as? String else { return nil }
    return URL(string: "\(scheme):\(destination.path)")
}

// MARK: Next event

struct NextEventEntry: TimelineEntry {
    let date: Date
    let event: EventItem?
    /// False when the list could not be loaded, which is different from having no events.
    let isKnown: Bool
}

/// Shows public events only, because a widget can be seen on a locked screen.
struct NextEventProvider: TimelineProvider {
    func placeholder(in _: Context) -> NextEventEntry { NextEventEntry(date: Date(), event: nil, isKnown: true) }

    func getSnapshot(in _: Context, completion: @escaping @Sendable (NextEventEntry) -> Void) {
        Task { await completion(load()) }
    }

    func getTimeline(in _: Context, completion: @escaping @Sendable (Timeline<NextEventEntry>) -> Void) {
        Task {
            let entry = await load()
            let hour = Date(timeIntervalSinceNow: entry.isKnown ? 3600 : 900)
            let ends = entry.event.map { $0.endsAt ?? $0.startsAt.addingTimeInterval(3600) } ?? hour
            completion(Timeline(
                entries: [entry],
                policy: .after(min(hour, max(ends, Date(timeIntervalSinceNow: 300))))
            ))
        }
    }

    private func load() async -> NextEventEntry {
        let now = Date()
        guard let config = try? SpaceConfig.bundled(), let service = config.service(.events),
              service.supports(.publicEvents)
        else { return NextEventEntry(date: now, event: nil, isKnown: false) }
        let transport: any HTTPTransport = config.usesSampleData ? SampleBackend() : URLSessionTransport()
        let events = EventsService(
            client: APIClient(baseURL: service.baseURL, transport: transport, cache: ResponseCache(name: "widget")),
            source: .publicFeed
        )
        let fresh = try? await events.upcoming(now: now)
        let list = if let fresh { fresh } else { await events.cachedUpcoming(now: now)?.value }
        return NextEventEntry(date: now, event: list?.first { !$0.status.isOff }, isKnown: list != nil)
    }
}

struct NextEventWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "next-event", provider: NextEventProvider()) { entry in
            NextEventView(entry: entry).containerBackground(.background, for: .widget)
        }
        .configurationDisplayName("Next event")
        .description("The next event at the space.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}

private struct NextEventView: View {
    let entry: NextEventEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Next event").font(.caption).foregroundStyle(.secondary)
            if let event = entry.event {
                Text(event.title).font(.headline)
                // An exact day, because a widget can be on screen after "tomorrow" stops being true.
                Text(DateText().day(event.startsAt, now: entry.date)).font(.subheadline)
                Text(DateText().time(event.startsAt)).font(.subheadline)
            } else {
                Text(entry.isKnown ? "No upcoming events" : "Could not check").font(.headline)
            }
        }
        .minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .widgetURL(entry.event.flatMap { link(to: .event($0.id)) })
    }
}

// MARK: Running print

struct PrintActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: PrintActivityAttributes.self) { context in
            VStack(alignment: .leading, spacing: 8) {
                Text("Your print on \(context.attributes.printerName)").font(.headline)
                if context.isStale {
                    Text("It should have finished. Open the app to check.")
                } else {
                    ProgressView(
                        timerInterval: context.state.startedAt ... context.state.finishesAt,
                        countsDown: false
                    ) {
                        Text("Should finish at \(DateText().time(context.state.finishesAt))")
                    } currentValueLabel: { EmptyView() }
                }
            }
            .padding()
            .widgetURL(link(to: .printer(context.attributes.printerID)))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.bottom) {
                    Text(
                        "\(context.attributes.printerName): should finish at \(DateText().time(context.state.finishesAt))"
                    )
                }
            } compactLeading: {
                Image(systemName: "printer").accessibilityLabel("Your print")
            } compactTrailing: {
                Text(DateText().time(context.state.finishesAt))
            } minimal: {
                Image(systemName: "printer").accessibilityLabel("Your print")
            }
            .widgetURL(link(to: .printer(context.attributes.printerID)))
        }
    }
}
