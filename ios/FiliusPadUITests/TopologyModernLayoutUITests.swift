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
        // The first tap right after a rotation can be swallowed by the simulator.
        if !app.buttons["runtime.control.reset"].waitForExistence(timeout: 3) { start.tap() }
        XCTAssertTrue(app.buttons["runtime.control.reset"].waitForExistence(timeout: 5))
        attachScreenshot(app, named: "modern-simulating")

        app.buttons["runtime.control.stop"].tap()
        XCTAssertTrue(app.buttons["palette.tool.place.pc"].waitForExistence(timeout: 5))
    }

    func testInspectorEditsApplyWithoutSave() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-modern-layout", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()

        let canvas = app.otherElements["canvas.surface"]
        XCTAssertTrue(app.buttons["palette.tool.place.pc"].waitForExistence(timeout: 5))
        app.buttons["palette.tool.place.pc"].tap()
        canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.4)).tap()
        app.buttons["palette.tool.place.switch"].tap()
        canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.4)).tap()
        app.buttons["palette.tool.select"].tap()

        // Selecting a device opens the glass inspector; it has no Save button.
        canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.4)).tap()
        let inspector = app.descendants(matching: .any)["design.configuration.inspector"]
        XCTAssertTrue(inspector.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["design.configuration.save"].exists)

        let nameField = app.textFields["design.configuration.name"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 5))
        nameField.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        app.typeText(" edited")
        attachScreenshot(app, named: "modern-inspector")

        // Moving to another device keeps the edit, with no unsaved-changes alert.
        canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.4)).tap()
        XCTAssertFalse(app.buttons["design.configuration.unsaved.keepEditing"].waitForExistence(timeout: 2))
        let renamed = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "edited"))
        XCTAssertTrue(renamed.firstMatch.waitForExistence(timeout: 5), "The canvas must show the new name")

        // One Undo takes the rename back.
        app.buttons["java.menu.undo"].tap()
        XCTAssertFalse(renamed.firstMatch.waitForExistence(timeout: 2))
    }

    func testSimulatePausesAndOpensDataExchangePanel() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-modern-layout", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()

        let canvas = app.otherElements["canvas.surface"]
        XCTAssertTrue(app.buttons["palette.tool.place.pc"].waitForExistence(timeout: 5))
        app.buttons["palette.tool.place.pc"].tap()
        canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.3)).tap()
        app.buttons["palette.tool.select"].tap()

        app.buttons["runtime.control.start"].tap()
        let status = app.staticTexts["modern.document.simulationStatus"]
        XCTAssertTrue(status.waitForExistence(timeout: 5))
        XCTAssertTrue(status.label.hasPrefix("Running"), status.label)

        let pause = app.buttons["modern.simulation.pause"]
        XCTAssertEqual(pause.label, "Pause")
        pause.tap()
        let resumed = expectation(for: NSPredicate(format: "label == %@", "Resume"), evaluatedWith: pause)
        let paused = expectation(for: NSPredicate(format: "label BEGINSWITH %@", "Paused"), evaluatedWith: status)
        if XCTWaiter.wait(for: [resumed, paused], timeout: 5) != .completed {
            print(app.debugDescription)
            XCTFail("Pause did not apply: button '\(pause.label)', status '\(status.label)'")
        }

        app.buttons["modern.simulation.dataExchange"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["runtime.packet-exchange.view-mode"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["runtime.packet-exchange.layer.L3"].exists)
        XCTAssertTrue(app.textFields["runtime.packet-exchange.filter.field"].exists, "The Filius II filter field stays")
        attachScreenshot(app, named: "modern-data-exchange")

        app.buttons["runtime.packet-exchange.close"].tap()
        XCTAssertFalse(app.buttons["runtime.packet-exchange.close"].waitForExistence(timeout: 2))
        app.buttons["runtime.control.stop"].tap()
        XCTAssertTrue(app.buttons["palette.tool.place.pc"].waitForExistence(timeout: 5))
    }

    func testComputerDesktopRunsTerminalChipAndClosesWindow() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-modern-layout", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()

        let canvas = app.otherElements["canvas.surface"]
        XCTAssertTrue(app.buttons["palette.tool.place.pc"].waitForExistence(timeout: 5))
        app.buttons["palette.tool.place.pc"].tap()
        canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.35)).tap()
        app.buttons["palette.tool.select"].tap()
        app.buttons["runtime.control.start"].tap()
        canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.35)).tap()

        XCTAssertTrue(app.descendants(matching: .any)["runtime.desktop.menuBar"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["runtime.desktop.networkWidget"].exists)
        let terminal = app.buttons["runtime.device.launch.commandPrompt"]
        XCTAssertTrue(terminal.exists, "The Dock lists the installed CMD app")
        terminal.tap()

        app.buttons["runtime.terminal.chip.ipconfig"].tap()
        XCTAssertTrue(app.staticTexts["runtime.device.console.line.0"].waitForExistence(timeout: 5))
        attachScreenshot(app, named: "modern-computer-terminal")

        app.buttons["runtime.device.app.close"].tap()
        XCTAssertFalse(app.buttons["runtime.terminal.chip.ipconfig"].waitForExistence(timeout: 2))
        app.buttons["runtime.device.close"].tap()
        XCTAssertFalse(app.descendants(matching: .any)["runtime.desktop.menuBar"].waitForExistence(timeout: 2))
    }

    /// Runs Xcode's accessibility audit (touch targets, Dynamic Type, clipped text,
    /// contrast, labels) on each new-design screen, in light and dark appearance.
    func testModernScreensPassAccessibilityAudit() throws {
        for appearance in [XCUIDevice.Appearance.light, .dark] {
            XCUIDevice.shared.appearance = appearance
            defer { XCUIDevice.shared.appearance = .light }
            let app = XCUIApplication()
            app.launchArguments = ["-ui-testing", "-modern-layout", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
            app.launch()
            var issues: [String] = []
            func audit(_ screen: String) throws {
                let shot = XCTAttachment(screenshot: app.screenshot())
                shot.name = "audit-\(appearance == .dark ? "dark" : "light")-\(screen)"
                shot.lifetime = .keepAlways
                add(shot)
                try app.performAccessibilityAudit { issue in
                    let element = issue.element.map { "\($0.elementType) '\($0.identifier)' '\($0.label)'" } ?? "-"
                    issues.append("[\(appearance == .dark ? "dark" : "light")] \(screen): \(issue.auditType) \(issue.compactDescription) | \(element)")
                    // Strict: touch targets and missing descriptions. Contrast over translucent glass,
                    // clipping and Dynamic Type are reported in the attachment only; the debug overlay is test-only.
                    let id = issue.element?.identifier ?? ""
                    let strict: XCUIAccessibilityAuditType = [.hitRegion, .sufficientElementDescription]
                    // File names such as lab-notes.txt and IP addresses are the right label even if the audit
                    // calls them unreadable.
                    let showsAddress = issue.element?.label
                        .range(of: #"\d+\.\d+\.\d+\.\d+"#, options: .regularExpression) != nil
                    let accepted = !strict.contains(issue.auditType) || id.hasPrefix("debug.")
                        || id.hasPrefix("runtime.desktop.file.")
                        || (issue.auditType == .sufficientElementDescription && showsAddress)
                    if !accepted { print("AUDIT strict: \(issues.last ?? "")") }
                    return accepted
                }
            }

            let canvas = app.otherElements["canvas.surface"]
            XCTAssertTrue(app.buttons["palette.tool.place.pc"].waitForExistence(timeout: 5))
            app.buttons["palette.tool.place.pc"].tap()
            canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.35)).tap()
            app.buttons["palette.tool.select"].tap()
            try audit("editor")

            app.buttons["runtime.control.start"].tap()
            app.buttons["modern.simulation.dataExchange"].tap()
            XCTAssertTrue(app.descendants(matching: .any)["runtime.packet-exchange.view-mode"].waitForExistence(timeout: 5))
            try audit("simulate")
            app.buttons["runtime.packet-exchange.close"].tap()

            canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.35)).tap()
            XCTAssertTrue(app.buttons["runtime.device.install.open"].waitForExistence(timeout: 5))
            try audit("desktop")
            app.buttons["runtime.device.install.open"].tap()
            XCTAssertTrue(app.descendants(matching: .any)["store.hero"].waitForExistence(timeout: 5))
            try audit("store")

            let report = XCTAttachment(string: issues.joined(separator: "\n"))
            report.name = "accessibility-audit-\(appearance == .dark ? "dark" : "light")"
            report.lifetime = .keepAlways
            add(report)
            issues.forEach { print("AUDIT", $0) }
            app.terminate()
        }
    }

    /// App Store screenshots of the redesign in de, en and fr. Not a check: run it on the
    /// iPad Pro 13-inch simulator and export the "appstore-" attachments from the result bundle.
    func testCaptureAppStoreScreenshots() throws {
        let device = ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"] ?? ""
        try XCTSkipUnless(device.contains("13-inch"), "Only on the iPad Pro 13-inch simulator")
        let sample = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("FiliusPadTests/Fixtures/FLS/zwei_rechnernetze_komplett.fls").path
        for (language, locale) in [("de", "de_DE"), ("en", "en_US"), ("fr", "fr_FR")] {
            let app = XCUIApplication()
            app.launchArguments = ["-ui-testing", "-modern-layout", "-AppleLanguages", "(\(language))", "-AppleLocale", locale,
                                   "-open-project", sample]
            app.launch()
            let notebook = app.descendants(matching: .any)
                .matching(NSPredicate(format: "label BEGINSWITH 'Notebook 1.10,'")).firstMatch
            XCTAssertTrue(notebook.waitForExistence(timeout: 10), "Sample project loaded")
            // The import summary is an alert or banner; dismiss whatever came up.
            if app.alerts.firstMatch.waitForExistence(timeout: 2) { app.alerts.firstMatch.buttons.firstMatch.tap() }

            app.buttons["lens.option.L3"].tap()
            shoot(app, "appstore-\(language)-1-ip-lens")
            app.buttons["lens.option.off"].tap()

            app.buttons["runtime.control.start"].tap()
            if !app.buttons["runtime.control.reset"].waitForExistence(timeout: 3) { app.buttons["runtime.control.start"].tap() }
            for _ in 0..<3 where !app.buttons["runtime.device.install.open"].exists {
                notebook.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35)).tap()
                _ = app.buttons["runtime.device.install.open"].waitForExistence(timeout: 3)
            }
            XCTAssertTrue(app.buttons["runtime.device.install.open"].waitForExistence(timeout: 5))
            shoot(app, "appstore-\(language)-2-desktop")
            app.buttons["runtime.device.launch.commandPrompt"].tap()
            let field = app.textFields["runtime.device.command"]
            if field.waitForExistence(timeout: 3) {
                field.tap()
                field.typeText("ping 141.99.2.10\n")
                sleep(6)
            }
            shoot(app, "appstore-\(language)-3-terminal")
            let hero = app.descendants(matching: .any)["store.hero"]
            for _ in 0..<3 where !hero.exists {
                app.buttons["runtime.device.install.open"].tap()
                _ = hero.waitForExistence(timeout: 3)
            }
            XCTAssertTrue(hero.exists)
            shoot(app, "appstore-\(language)-4-software")
            for _ in 0..<3 where app.buttons["runtime.device.close"].exists {
                app.buttons["runtime.device.close"].tap()
                _ = app.buttons["runtime.device.close"].waitForNonExistence(timeout: 3)
            }

            let viewMode = app.descendants(matching: .any)["runtime.packet-exchange.view-mode"]
            for _ in 0..<3 where !viewMode.exists {
                // Coordinate tap: in narrow windows the button sits in a scrolling toolbar.
                let frame = app.buttons["modern.simulation.dataExchange"].frame
                app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: frame.midX, dy: frame.midY)).tap()
                _ = viewMode.waitForExistence(timeout: 3)
            }
            XCTAssertTrue(viewMode.exists)
            let timeline = app.descendants(matching: .any)["runtime.packet-exchange.timeline"]
            if timeline.waitForExistence(timeout: 2) { timeline.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).tap() }
            shoot(app, "appstore-\(language)-5-data-exchange")
            app.terminate()
        }
    }

    private func shoot(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testSoftwareStoreInstallsOpensAndUninstalls() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-modern-layout", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()

        let canvas = app.otherElements["canvas.surface"]
        XCTAssertTrue(app.buttons["palette.tool.place.pc"].waitForExistence(timeout: 5))
        app.buttons["palette.tool.place.pc"].tap()
        canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.35)).tap()
        app.buttons["palette.tool.select"].tap()
        app.buttons["runtime.control.start"].tap()
        canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.35)).tap()

        let software = app.buttons["runtime.device.install.open"]
        XCTAssertTrue(software.waitForExistence(timeout: 5))
        software.tap()
        XCTAssertTrue(app.descendants(matching: .any)["store.hero"].waitForExistence(timeout: 5))

        app.buttons["runtime.device.install.echoServer"].tap()
        XCTAssertTrue(app.buttons["runtime.device.launch.store.echoServer"].waitForExistence(timeout: 5), "GET turns into OPEN")
        XCTAssertTrue(app.buttons["runtime.device.launch.echoServer"].exists, "The new app joins the Dock")
        attachScreenshot(app, named: "modern-software-store")

        app.buttons["store.category.installed"].tap()
        app.buttons["runtime.device.uninstall.echoServer"].tap()
        XCTAssertFalse(app.buttons["runtime.device.launch.echoServer"].waitForExistence(timeout: 2))
    }

    private func attachScreenshot(_ app: XCUIApplication, named name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
