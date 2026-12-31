import XCTest

/// Runs on the example brand, which uses sample data, and on real brands signed out.
@MainActor
final class MemberAppUITests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() async throws {
        continueAfterFailure = false
        app.launch()
    }

    private var isSample: Bool { Bundle(for: Self.self).bundleIdentifier?.hasPrefix("org.example.") == true }

    private func signIn() throws {
        try XCTSkipUnless(isSample, "Only the example brand can sign in without a server")
        let button = app.buttons["Sign in"].firstMatch
        for _ in 0 ..< 6 where !(button.exists && button.isHittable) { app.swipeUp() }
        button.tap()
        XCTAssertTrue(app.staticTexts["What to know"].waitForExistence(timeout: 5))
    }

    private func openTab(_ name: String) {
        app.buttons[name].firstMatch.tap()
        XCTAssertTrue(app.navigationBars[name].waitForExistence(timeout: 5))
    }

    /// Saves a picture for review, then lists every problem the system audit finds.
    private func audit(_ name: String) throws {
        let picture = XCTAttachment(screenshot: app.screenshot())
        picture.name = name
        picture.lifetime = .keepAlways
        add(picture)
        var problems: [String] = []
        try app.performAccessibilityAudit(
            for: [.contrast, .elementDetection, .hitRegion, .sufficientElementDescription, .trait]
        ) { issue in
            // Skip what the system draws, and rows that are scrolled away or half covered by the tab bar.
            guard let element = issue.element, element.exists, element.isHittable else { return true }
            let bars = [self.app.navigationBars.firstMatch, self.app.tabBars.firstMatch].filter(\.exists).map(\.frame)
            if bars.contains(where: { $0.intersects(element.frame) }) { return true }
            problems.append("\(issue.compactDescription): \(element.label)")
            return true
        }
        XCTAssertEqual(problems, [], name)
    }

    func testAGuestSeesThePublicAppAndTheSignInButton() throws {
        XCTAssertTrue(app.buttons["Sign in"].firstMatch.waitForExistence(timeout: 15))
        XCTAssertTrue(app.buttons["Events"].firstMatch.exists)
        XCTAssertFalse(app.buttons["Printers"].exists)
        XCTAssertFalse(app.buttons["Membership"].exists)
        try audit("Home, signed out")
        openTab("Events")
        XCTAssertTrue(app.cells.firstMatch.waitForExistence(timeout: 15))
        try audit("Events, signed out")
        openTab("Documents")
        try audit("Documents, signed out")
    }

    func testEveryTabPassesTheAccessibilityAudit() throws {
        try signIn()
        try audit("Home, signed in")
        for tab in ["Events", "Printers", "Documents", "Membership"] {
            openTab(tab)
            try audit(tab)
        }
    }

    func testClaimAPrint() throws {
        try signIn()
        openTab("Printers")
        app.staticTexts["Fast printer"].firstMatch.tap()
        app.buttons["Claim this print"].tap()
        app.buttons["Claim it"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["This print is now yours."].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Claim this print"].exists)
        try audit("Printer")
    }

    func testBookAPlace() throws {
        try signIn()
        openTab("Events")
        app.staticTexts["Laser cutter training"].firstMatch.tap()
        app.buttons["Book a place"].tap()
        XCTAssertTrue(app.staticTexts["Your place is booked."].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Give up my place"].waitForExistence(timeout: 5))
        try audit("Event")
    }

    func testReadAMessage() throws {
        try signIn()
        openTab("Membership")
        app.buttons["Messages"].firstMatch.tap()
        app.staticTexts["Laser cutter training"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Reply"].waitForExistence(timeout: 5))
        try audit("Message")
    }

    func testSignOutReturnsToThePublicApp() throws {
        try signIn()
        app.buttons["Settings"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Account"].waitForExistence(timeout: 5))
        try audit("Settings")
        app.buttons["Sign out"].firstMatch.tap()
        app.buttons.matching(identifier: "Sign out").allElementsBoundByIndex.last?.tap()
        XCTAssertTrue(app.staticTexts["Coming up"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Printers"].exists)
    }

    /// At the largest text size every screen must still work. The pictures are for a person to check.
    func testLargestTextSize() throws {
        app.terminate()
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        try signIn()
        for tab in ["Home", "Events", "Printers", "Membership"] {
            // On iPad the tab strip scrolls sideways when its names do not fit.
            if !app.buttons[tab].firstMatch.exists { app.buttons["Documents"].firstMatch.swipeLeft() }
            app.buttons[tab].firstMatch.tap()
            let picture = XCTAttachment(screenshot: app.screenshot())
            picture.name = "Largest text, \(tab)"
            picture.lifetime = .keepAlways
            add(picture)
        }
        XCTAssertTrue(app.navigationBars["Membership"].exists)
    }
}
