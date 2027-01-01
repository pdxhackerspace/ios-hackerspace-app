import XCTest

/// What every test needs. Runs on the example brand, which uses sample data, and on real brands signed out.
@MainActor
class AppTestCase: XCTestCase {
    let app = XCUIApplication()
    /// Long enough for a slow hosted machine. A test goes on as soon as the thing appears.
    let patience: TimeInterval = 30

    override func setUp() async throws {
        continueAfterFailure = false
        app.launch()
    }

    var isSample: Bool { Bundle(for: Self.self).bundleIdentifier?.hasPrefix("org.example.") == true }

    func signIn() throws {
        try XCTSkipUnless(isSample, "Only the example brand can sign in without a server")
        reach(app.buttons["Sign in"].firstMatch).tap()
        XCTAssertTrue(app.staticTexts["What to know"].waitForExistence(timeout: patience))
    }

    func openTab(_ name: String) {
        app.buttons[name].firstMatch.tap()
        XCTAssertTrue(app.navigationBars[name].waitForExistence(timeout: patience))
    }

    /// Saves a picture for review, then lists every problem the system audit finds.
    func audit(_ name: String) throws {
        let picture = XCTAttachment(screenshot: app.screenshot())
        picture.name = name
        picture.lifetime = .keepAlways
        add(picture)
        var problems: [String] = []
        try app.performAccessibilityAudit(
            for: [.contrast, .elementDetection, .hitRegion, .sufficientElementDescription, .trait]
        ) { issue in
            // Skip what the system draws, disabled buttons, and rows that are scrolled away.
            guard let element = issue.element, element.exists, element.isHittable, element.isEnabled,
                  !self.isBesideABar(element, issue.auditType)
            else { return true }
            problems.append("\(issue.compactDescription): \(element.label)")
            return true
        }
        XCTAssertEqual(problems, [], name)
    }

    /// Whether a bar or the keyboard explains the problem. Only ones on screen count: a sheet covers the bars behind
    /// it, and a keyboard that has gone can still exist.
    private func isBesideABar(_ element: XCUIElement, _ problem: XCUIAccessibilityAuditType) -> Bool {
        let frame = element.frame
        let bars = (app.navigationBars.allElementsBoundByIndex + app.tabBars.allElementsBoundByIndex)
            .filter(\.isHittable).map(\.frame)
        // Text fades out a little before it reaches a bar. That changes its contrast and nothing else.
        let fade: CGFloat = problem == .contrast ? 50 : 0
        if bars.contains(where: { $0.insetBy(dx: 0, dy: -fade).intersects(frame) }) { return true }

        let keyboard = app.keyboards.firstMatch
        guard keyboard.exists else { return false }
        let keys = keyboard.frame.intersection(app.frame)
        guard keys.height > 100 else { return false }
        if keys.intersects(frame) { return true }
        // Word suggestions sit just above the keys, and empty ones have no name.
        let suggestions = CGRect(x: keys.minX, y: keys.minY - 50, width: keys.width, height: 50)
        return problem == .sufficientElementDescription && element.label.isEmpty && suggestions.contains(frame)
    }

    func wait(for element: XCUIElement, value: String) -> Bool {
        let expected = expectation(for: NSPredicate(format: "value == %@", value), evaluatedWith: element)
        return XCTWaiter().wait(for: [expected], timeout: patience) == .completed
    }

    /// A field that can grow is a text view to the system, and one that cannot is a text field.
    func field(_ label: String) -> XCUIElement {
        let types = [XCUIElement.ElementType.textField, .textView].map { NSNumber(value: $0.rawValue) }
        return app.descendants(matching: .any)
            .matching(NSPredicate(format: "elementType IN %@ AND label == %@", types, label)).firstMatch
    }

    /// Scrolls until something can be tapped.
    func reach(_ element: XCUIElement) -> XCUIElement {
        for _ in 0 ..< 6 where !(element.exists && element.isHittable) { app.swipeUp() }
        return element
    }
}

@MainActor
final class BrowsingTests: AppTestCase {
    func testAGuestSeesThePublicAppAndTheSignInButton() throws {
        XCTAssertTrue(app.buttons["Sign in"].firstMatch.waitForExistence(timeout: patience))
        XCTAssertTrue(app.buttons["Events"].firstMatch.exists)
        XCTAssertFalse(app.buttons["Printers"].exists)
        XCTAssertFalse(app.buttons["Membership"].exists)
        try audit("Home, signed out")
        openTab("Events")
        XCTAssertTrue(app.cells.firstMatch.waitForExistence(timeout: patience))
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

    func testReadAMessage() throws {
        try signIn()
        openTab("Membership")
        app.buttons["Messages"].firstMatch.tap()
        app.staticTexts["Laser cutter training"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Reply"].waitForExistence(timeout: patience))
        try audit("Message")
    }

    func testSignOutReturnsToThePublicApp() throws {
        try signIn()
        app.buttons["Settings"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Account"].waitForExistence(timeout: patience))
        try audit("Settings")
        let signOut = app.buttons["Sign out"].firstMatch
        let covered = signOut.frame
        signOut.tap()
        // The question has a button with the same name as the one it covers, and can list it more than once.
        let confirm = {
            self.app.buttons.matching(identifier: "Sign out").allElementsBoundByIndex
                .first { $0.isHittable && $0.frame != covered }
        }
        let ready = expectation(for: NSPredicate { _, _ in
            MainActor.assumeIsolated { confirm() != nil }
        }, evaluatedWith: nil)
        wait(for: [ready], timeout: patience)
        try XCTUnwrap(confirm()).tap()
        XCTAssertTrue(app.staticTexts["Coming up"].waitForExistence(timeout: patience))
        XCTAssertFalse(app.buttons["Printers"].exists)
    }
}

@MainActor
final class ActionTests: AppTestCase {
    func testClaimAPrint() throws {
        try signIn()
        openTab("Printers")
        app.staticTexts["Fast printer"].firstMatch.tap()
        reach(app.buttons["Claim this print"]).tap()
        app.buttons["Claim it"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["This print is now yours."].waitForExistence(timeout: patience))
        XCTAssertFalse(app.buttons["Claim this print"].exists)
        try audit("Printer")
    }

    func testBookAPlace() throws {
        try signIn()
        openTab("Events")
        app.staticTexts["Laser cutter training"].firstMatch.tap()
        app.buttons["Book a place"].tap()
        XCTAssertTrue(app.staticTexts["Your place is booked."].waitForExistence(timeout: patience))
        XCTAssertTrue(app.buttons["Give up my place"].waitForExistence(timeout: patience))
        try audit("Event")
    }

    func testClearAFailedPrint() throws {
        try signIn()
        openTab("Printers")
        app.staticTexts["Fast printer"].firstMatch.tap()
        reach(app.buttons["Clear this print"]).tap()
        let send = app.buttons["Clear it"]
        XCTAssertTrue(send.waitForExistence(timeout: patience))
        XCTAssertFalse(send.isEnabled)
        app.buttons["No, it failed"].tap()
        reach(app.buttons["Spaghetti"]).tap()
        app.swipeUp()
        try audit("Clear a print")
        reach(send).tap()
        XCTAssertTrue(app.staticTexts["The print is cleared."].waitForExistence(timeout: patience))
    }
}

@MainActor
final class WritingTests: AppTestCase {
    func testGetAParkingPermit() throws {
        try signIn()
        openTab("Membership")
        app.buttons["Project parking"].firstMatch.tap()
        reach(app.buttons["Get a parking permit"]).tap()
        field("What is the project?").tap()
        app.typeText("Kayak")
        field("Where in the space is it?").tap()
        app.typeText("Yard")
        try audit("Parking permit")
        reach(app.buttons["Get permit"]).tap()
        XCTAssertTrue(app.staticTexts["Your permit is ready."].waitForExistence(timeout: patience))
        try audit("Project parking")
    }

    func testWriteAMessage() throws {
        try signIn()
        openTab("Membership")
        app.buttons["Messages"].firstMatch.tap()
        app.buttons["Write a message"].firstMatch.tap()
        let board = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'The board'"))
            .firstMatch
        XCTAssertTrue(board.waitForExistence(timeout: patience))
        board.tap()
        reach(field("What is it about?")).tap()
        app.typeText("Keys")
        reach(field("Message")).tap()
        app.typeText("My key does not open the side door.")
        try audit("Write a message")
        reach(app.buttons["Send message"]).tap()
        XCTAssertTrue(app.staticTexts["Your message was sent."].waitForExistence(timeout: patience))
    }

    func testAskForAReminder() throws {
        try signIn()
        // An earlier run on this simulator may have left reminders on. This turns them all off.
        var category = openEventNotifications()
        if category.value as? String == "1" {
            category.switches.firstMatch.tap()
            XCTAssertTrue(wait(for: category, value: "0"))
        }
        app.navigationBars["Notifications"].buttons.firstMatch.tap()
        let done = app.buttons["Done"].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: patience))
        done.tap()

        openTab("Events")
        app.staticTexts["Electronics night"].firstMatch.tap()
        let toggle = app.switches["Remind me 1 hour before"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: patience))
        XCTAssertEqual(reach(toggle).value as? String, "0")
        toggle.switches.firstMatch.tap()
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow"]
        if allow.waitForExistence(timeout: 5) { allow.tap() }
        XCTAssertTrue(toggle.waitForExistence(timeout: patience))
        XCTAssertTrue(wait(for: toggle, value: "1"))
        try audit("Reminder")
        // The switch is on while iOS is still answering. This one is on only once the reminder is saved.
        openTab("Home")
        category = openEventNotifications()
        XCTAssertTrue(wait(for: category, value: "1"))
        // Sample events move with the clock, so a reminder left on would announce a new time during another test.
        category.switches.firstMatch.tap()
        XCTAssertTrue(wait(for: category, value: "0"))
    }

    /// Opens notification settings from Home, and returns the switch for events.
    private func openEventNotifications() -> XCUIElement {
        app.buttons["Settings"].firstMatch.tap()
        reach(app.buttons["Notifications"].firstMatch).tap()
        let category = app.switches.matching(NSPredicate(format: "label BEGINSWITH %@", "Events you chose")).firstMatch
        XCTAssertTrue(category.waitForExistence(timeout: patience))
        return category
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
