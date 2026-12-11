import XCTest

/// Redesign Phase 1: the glass layout. Other UI tests run on the classic layout.
final class TopologyModernLayoutUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testModernLayoutShowsLabeledChromeAndRunsSimulation() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-modern-layout", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()

        let start = app.buttons["runtime.control.start"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        XCTAssertFalse(app.otherElements["java.mainMenu"].exists, "Classic menu bar must be hidden")
        for identifier in ["palette.toggle", "java.menu.undo", "java.menu.redo", "modern.toolbar.share", "palette.tool.select", "palette.tool.connect", "palette.tool.place.pc"] {
            XCTAssertTrue(app.buttons[identifier].exists, "Missing \(identifier)")
        }
        // Every chrome button carries visible text, not just an icon.
        XCTAssertEqual(app.buttons["runtime.control.start"].label, "Simulate")
        XCTAssertEqual(app.buttons["palette.tool.connect"].label, "Cable")
        attachScreenshot(app, named: "modern-empty")

        let canvas = app.otherElements["canvas.surface"]
        app.buttons["palette.tool.place.pc"].tap()
        canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.4)).tap()
        app.buttons["palette.tool.place.switch"].tap()
        canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.4)).tap()
        app.buttons["palette.tool.select"].tap()
        attachScreenshot(app, named: "modern-two-devices")
        XCUIDevice.shared.orientation = .landscapeLeft
        attachScreenshot(app, named: "modern-two-devices-landscape")
        XCUIDevice.shared.orientation = .portrait

        start.tap()
        XCTAssertTrue(app.buttons["runtime.control.reset"].waitForExistence(timeout: 5))
        attachScreenshot(app, named: "modern-simulating")

        app.buttons["runtime.control.stop"].tap()
        XCTAssertTrue(app.buttons["palette.tool.place.pc"].waitForExistence(timeout: 5))
    }

    private func attachScreenshot(_ app: XCUIApplication, named name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
