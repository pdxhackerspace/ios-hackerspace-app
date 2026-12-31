import Foundation
@testable import SpaceCore
import Testing

struct ConfigTests {
    static let brands: URL = {
        var url = URL(filePath: #filePath)
        for _ in 0 ..< 5 { url.deleteLastPathComponent() }
        return url.appending(path: "Config/Brands")
    }()

    @Test func everyBrandIsValid() throws {
        let names = try FileManager.default.contentsOfDirectory(atPath: Self.brands.path())
            .filter { !$0.hasPrefix(".") }
        #expect(names.count >= 2)
        for name in names {
            let data = try Data(contentsOf: Self.brands.appending(path: "\(name)/space.json"))
            let config = try SpaceConfig.decode(data)
            #expect(!config.space.name.isEmpty)
        }
    }

    /// Asset catalogs read "1" as 1 of 255, which makes a colour invisible. Require decimals.
    @Test func accentColoursAreOpaque() throws {
        for name in try FileManager.default.contentsOfDirectory(atPath: Self.brands.path()) where !name.hasPrefix(".") {
            let file = Self.brands.appending(path: "\(name)/Assets.xcassets/AccentColor.colorset/Contents.json")
            let text = try String(contentsOf: file, encoding: .utf8)
            #expect(text.matches(of: /"alpha": "1\.0+"/).count == 2, "\(name)")
            #expect(text.matches(of: /"(red|green|blue)": "[01]\.\d+"/).count == 6, "\(name)")
        }
    }

    private func config(capabilities: String, link: String = "https://example.org") throws -> SpaceConfig {
        try SpaceConfig.decode(Data("""
        {"space": {"name": "S", "about": "A"}, "environment": "test",
         "services": {"printers": {"kind": "k", "baseURL": "https://p.example.org", "capabilities": [\(capabilities)]}},
         "features": ["printers", "events"],
         "links": [{"title": "P", "url": "\(link)", "place": "web", "replacedBy": "printers"}]}
        """.utf8))
    }

    @Test func aFeatureNeedsItsCapabilityAndASignedInMember() throws {
        let ready = try config(capabilities: "\"member-tokens\"")
        #expect(ready.isAvailable(.printers, signedIn: true))
        #expect(!ready.isAvailable(.printers, signedIn: false))
        #expect(try !config(capabilities: "").isAvailable(.printers, signedIn: true))
        #expect(!ready.isAvailable(.events, signedIn: true)) // Listed, but no service.
        #expect(!ready.isAvailable(.membership, signedIn: true)) // Not listed.
    }

    @Test func aWebLinkGivesWayToTheFeatureThatReplacesIt() throws {
        let ready = try config(capabilities: "\"member-tokens\"")
        #expect(ready.links(in: .web, signedIn: true).isEmpty)
        #expect(ready.links(in: .web, signedIn: false).count == 1)
    }

    @Test func plainHTTPIsRefused() {
        #expect(throws: SpaceConfigError.insecureURL("http://example.org")) {
            try config(capabilities: "", link: "http://example.org")
        }
    }
}

struct DateTextTests {
    private var text: DateText {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles") ?? .gmt
        return DateText(calendar: calendar, locale: Locale(identifier: "en_US"))
    }

    private func plain(_ value: String) -> String { value.replacingOccurrences(of: "\u{202F}", with: " ") }

    @Test func saysTheExactDayWithARelativeWord() {
        // 2027-01-01 08:00 UTC is midnight on Friday 1 January in Los Angeles.
        let evening = start.addingTimeInterval(18.5 * 3600)
        #expect(plain(text.moment(evening, now: start)) == "Today, Friday, January 1, 6:30 PM")
        #expect(text.relativeDay(start.addingTimeInterval(-60), now: start) == "Yesterday, Thursday, December 31, 2026")
        #expect(text.relativeDay(start.addingTimeInterval(3 * 86400), now: start) == "Monday, January 4")
        #expect(
            plain(text.span(from: evening, to: evening.addingTimeInterval(7200), now: start))
                == "Today, Friday, January 1, 6:30 PM to 8:30 PM"
        )
    }
}

struct AttentionTests {
    private func card(_ id: String, _ urgency: Urgency) -> HomeCard {
        HomeCard(id: id, urgency: urgency, symbol: "s", title: "t", detail: "d")
    }

    @Test func mostUrgentFirstAndOtherwiseInOrder() {
        let cards = [card("a", .information), card("b", .actionNeeded), card("c", .soon), card("d", .actionNeeded)]
        #expect(HomeCard.ordered(cards).map(\.id) == ["b", "d", "c", "a"])
    }

    @Test func destinationsSurviveBeingWrittenAsAPath() {
        for place in [Destination.event(4), .printer(2), .messages, .parking, .tab(.documents)] {
            #expect(Destination(path: place.path) == place)
        }
        #expect(Destination(path: "/event/x") == nil)
        #expect(Destination(path: "/oauth/callback") == nil)
        #expect(URL(string: "org.example.app:/event/4").flatMap(Destination.init(url:)) == .event(4))
    }
}
