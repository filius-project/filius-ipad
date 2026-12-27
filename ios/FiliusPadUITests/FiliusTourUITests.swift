import XCTest

/// The interactive tour, the appearance setting and the offline handbook, in the new design.
final class FiliusTourUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-modern-layout", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"] + extra
        app.launch()
        return app
    }

    private func attachScreenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func waitForStep(_ number: Int, in app: XCUIApplication, line: UInt = #line) {
        let progress = app.staticTexts["tour.progress"]
        let predicate = NSPredicate(format: "label BEGINSWITH %@", "\(number) /")
        let reached = expectation(for: predicate, evaluatedWith: progress)
        if XCTWaiter.wait(for: [reached], timeout: 10) != .completed {
            attachScreenshot("tour-stuck-before-\(number)")
            XCTFail("Tour did not reach step \(number); it shows \(progress.exists ? progress.label : "nothing")", line: line)
        }
    }

    /// Taps only once the button stopped moving: the tour card and the panels animate into place,
    /// and XCTest otherwise taps where the button was when the animation began.
    private func tapWhenSettled(_ button: XCUIElement) {
        var frame = button.frame
        for _ in 0..<20 {
            Thread.sleep(forTimeInterval: 0.25)
            let next = button.frame
            if next == frame { break }
            frame = next
        }
        button.tap()
    }

    func testTourWithRealControls() throws {
        let app = launch(["-start-tour"])
        XCTAssertTrue(app.buttons["tour.next"].waitForExistence(timeout: 10))
        attachScreenshot("tour-01-welcome")
        tapWhenSettled(app.buttons["tour.next"])

        // Same spots as FiliusTourTarget.slotFractions.
        let canvas = app.otherElements["canvas.surface"]
        func tapCanvas(_ x: CGFloat, _ y: CGFloat) {
            canvas.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)).tap()
        }

        waitForStep(2, in: app)
        attachScreenshot("tour-02-pick")
        // Everything outside the highlight is blocked.
        app.buttons["runtime.control.start"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertFalse(app.buttons["runtime.control.reset"].waitForExistence(timeout: 1))
        app.buttons["palette.tool.place.pc"].tap()
        attachScreenshot("tour-02-place")
        tapCanvas(0.36, 0.36)
        waitForStep(3, in: app)
        app.buttons["palette.tool.place.pc"].tap()
        tapCanvas(0.66, 0.36)
        waitForStep(4, in: app)
        app.buttons["palette.tool.place.switch"].tap()
        tapCanvas(0.51, 0.62)

        waitForStep(5, in: app)
        app.buttons["palette.tool.connect"].tap()
        attachScreenshot("tour-05-cable")
        tapCanvas(0.36, 0.36)
        tapCanvas(0.51, 0.62)
        waitForStep(6, in: app)
        tapWhenSettled(app.buttons["tour.perform"])

        waitForStep(7, in: app)
        tapCanvas(0.66, 0.36)
        attachScreenshot("tour-07-address")
        tapWhenSettled(app.buttons["tour.perform"])

        waitForStep(8, in: app)
        app.buttons["runtime.control.start"].tap()

        waitForStep(9, in: app)
        tapCanvas(0.36, 0.36)
        let terminal = app.buttons["runtime.device.launch.commandPrompt"]
        XCTAssertTrue(terminal.waitForExistence(timeout: 5))
        attachScreenshot("tour-09-computer")
        terminal.tap()
        let field = app.textFields["runtime.device.command"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("ping 192.168.0.11\n")
        XCTAssertTrue(app.buttons["tour.next"].waitForExistence(timeout: 10))
        attachScreenshot("tour-09-ping-done")
        tapWhenSettled(app.buttons["tour.next"])

        waitForStep(10, in: app)
        app.buttons["modern.simulation.dataExchange"].tap()
        XCTAssertTrue(app.buttons["tour.next"].waitForExistence(timeout: 5))
        attachScreenshot("tour-10-data-exchange")
        tapWhenSettled(app.buttons["tour.next"])

        waitForStep(11, in: app)
        attachScreenshot("tour-11-lens")
        app.buttons["lens.option.L3"].tap()
        XCTAssertTrue(app.buttons["tour.next"].waitForExistence(timeout: 5))
        tapWhenSettled(app.buttons["tour.next"])

        waitForStep(12, in: app)
        tapWhenSettled(app.buttons["java.mode.documentation"])
        XCTAssertTrue(app.buttons["tour.next"].waitForExistence(timeout: 5))
        attachScreenshot("tour-12-document")
        tapWhenSettled(app.buttons["tour.next"])

        waitForStep(13, in: app)
        attachScreenshot("tour-13-finish")
        tapWhenSettled(app.buttons["tour.next"])

        // The practice network is gone; the user's (empty) project is back.
        XCTAssertFalse(app.buttons["tour.next"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.buttons["palette.tool.place.pc"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.otherElements.matching(NSPredicate(format: "identifier BEGINSWITH %@", "canvas.node.")).count, 0)
        attachScreenshot("tour-14-after")
    }

    func testDarkModeToggleReachesDocumentMode() throws {
        let app = launch()
        func choose(_ title: String) {
            app.buttons["java.menu.overflow"].tap()
            let submenu = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Light or dark")).firstMatch
            XCTAssertTrue(submenu.waitForExistence(timeout: 5))
            submenu.tap()
            let option = app.buttons[title].firstMatch
            XCTAssertTrue(option.waitForExistence(timeout: 5))
            option.tap()
        }
        XCTAssertTrue(app.buttons["java.mode.documentation"].waitForExistence(timeout: 10))
        tapWhenSettled(app.buttons["java.mode.documentation"])
        XCTAssertTrue(app.buttons["documentation.tool.text"].waitForExistence(timeout: 5))
        choose("Dark")
        attachScreenshot("document-dark")
        app.buttons["java.menu.overflow"].tap()
        attachScreenshot("more-menu-dark")
        app.buttons["Settings"].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["productShell.settings.sheet"].waitForExistence(timeout: 5))
        attachScreenshot("settings-dark")
        app.buttons["productShell.settings.close"].tap()
        choose("Light")
        attachScreenshot("document-light")
        choose("Automatic")
    }

    func testHandbookAndItemHelpWorkOffline() throws {
        let app = launch()
        XCTAssertTrue(app.buttons["java.menu.overflow"].waitForExistence(timeout: 10))
        app.buttons["java.menu.overflow"].tap()
        app.buttons["Handbook"].firstMatch.tap()
        XCTAssertTrue(app.webViews.staticTexts["Fastest path"].waitForExistence(timeout: 20))
        attachScreenshot("handbook")
        app.buttons["handbook.close"].tap()

        app.buttons["palette.tool.place.router"].press(forDuration: 1.2)
        let help = app.buttons["What is this? (Router)"]
        XCTAssertTrue(help.waitForExistence(timeout: 5))
        help.tap()
        let more = app.buttons["itemHelp.handbook"]
        XCTAssertTrue(more.waitForExistence(timeout: 5))
        attachScreenshot("item-help-router")
        more.tap()
        XCTAssertTrue(app.webViews.staticTexts["Router"].waitForExistence(timeout: 20))
        attachScreenshot("item-help-handbook")
    }
}
