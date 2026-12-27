import XCTest
@testable import FiliusPad

final class FiliusTourTests: XCTestCase {
    private func reduce(_ state: inout TopologyEditorState, _ actions: TopologyEditorAction...) {
        for action in actions { TopologyEditorReducer.reduce(state: &state, action: action) }
    }

    func testStepsFollowTheRealEditorState() throws {
        var state = TopologyEditorState()
        XCTAssertEqual(FiliusTourStep.firstPC.guidance(.init(state: state)).targets, [.devicePC])
        reduce(&state, .setActiveTool(mode: .place(.pc)))
        XCTAssertEqual(FiliusTourStep.firstPC.guidance(.init(state: state)).targets, [.slot(0)])

        let first = UUID(), second = UUID(), hub = UUID()
        reduce(
            &state,
            .placeNode(kind: .pc, at: CGPoint(x: 100, y: 100), nodeID: first),
            .placeNode(kind: .pc, at: CGPoint(x: 400, y: 100), nodeID: second),
            .placeNode(kind: .networkSwitch, at: CGPoint(x: 250, y: 300), nodeID: hub)
        )
        XCTAssertTrue(FiliusTourStep.secondPC.isDone(.init(state: state)))
        XCTAssertTrue(FiliusTourStep.networkSwitch.isDone(.init(state: state)))
        XCTAssertFalse(FiliusTourStep.firstCable.isDone(.init(state: state)))

        for pc in [first, second] {
            reduce(&state, .setActiveTool(mode: .connect))
            let step: FiliusTourStep = pc == first ? .firstCable : .secondCable
            XCTAssertEqual(step.guidance(.init(state: state)).targets, [.node(pc)])
            reduce(&state, .startConnection(nodeID: pc, portID: try XCTUnwrap(state.graph.availablePortIDs(for: pc).first)))
            XCTAssertEqual(step.guidance(.init(state: state)).targets, [.node(hub)])
            reduce(&state, .completeConnection(nodeID: hub, portID: try XCTUnwrap(state.graph.availablePortIDs(for: hub).first)))
            XCTAssertTrue(step.isDone(.init(state: state)))
        }

        XCTAssertFalse(FiliusTourStep.address.isDone(.init(state: state)))
        reduce(&state, .saveDesignDeviceConfiguration(
            nodeID: second, displayName: "PC", hostLabelPolicy: nil,
            deviceConfiguration: TopologyRuntimeDeviceConfiguration(
                ipAddress: FiliusTourStep.secondAddress, subnetMask: "255.255.255.0"
            ),
            interfaceConfigurations: [], switchConfiguration: nil,
            remoteLinkConfiguration: nil, hostWirelessConfiguration: TopologyHostWirelessConfiguration()
        ))
        XCTAssertTrue(FiliusTourStep.address.isDone(.init(state: state)))

        reduce(&state, .startSimulation)
        XCTAssertTrue(FiliusTourStep.simulate.isDone(.init(state: state)))
        XCTAssertFalse(FiliusTourStep.ping.isDone(.init(state: state)))
        reduce(
            &state,
            .openRuntimeDevice(nodeID: first),
            .launchRuntimeProgram(nodeID: first, program: .commandPrompt),
            .executePing(nodeID: first, command: "ping \(FiliusTourStep.secondAddress)")
        )
        XCTAssertTrue(FiliusTourStep.ping.isDone(.init(state: state)), String(describing: state.lastPingEvent))
    }

    func testEveryStepHasTextInEveryLanguage() {
        let suffixes: [FiliusTourStep: [String]] = [
            .firstPC: ["pick", "place"], .secondPC: ["pick", "place"], .networkSwitch: ["pick", "place"],
            .firstCable: ["pick", "source", "destination"], .secondCable: ["pick", "source", "destination"],
            .address: ["select", "edit"], .simulate: ["tap"], .ping: ["open", "type", "done"],
            .dataExchange: ["tap", "done"], .lens: ["tap", "done"], .document: ["tap", "done"]
        ]
        for language in FiliusAppLanguage.allCases where language != .system {
            for step in FiliusTourStep.allCases {
                for suffix in ["title", "message"] + (suffixes[step] ?? []) {
                    assertLocalized("tour.guide.\(step).\(suffix)", language)
                }
            }
            for topic in FiliusHelpTopic.allCases {
                assertLocalized("help.topic.\(topic.rawValue).title", language)
                assertLocalized("help.topic.\(topic.rawValue).summary", language)
            }
            for mode in FiliusAppearance.allCases {
                assertLocalized("settings.appearance.mode.\(mode.rawValue)", language)
            }
        }
    }

    private func assertLocalized(_ key: String, _ language: FiliusAppLanguage) {
        XCTAssertNotEqual(FiliusLocalization.localized(key, language: language), key, "\(language) misses \(key)")
    }

    func testTourCardLeavesTargetsFree() {
        let card = CGSize(width: 340, height: 240)
        for container in [CGSize(width: 1180, height: 780), CGSize(width: 820, height: 1140), CGSize(width: 744, height: 1090)] {
            for index in FiliusTourTarget.slotFractions.indices {
                let center = FiliusTourTarget.slotCenter(index, in: container)
                let target = CGRect(x: center.x - 55, y: center.y - 55, width: 110, height: 110)
                let frame = FiliusTourCardPlacement.frame(card: card, in: container, avoiding: [target])
                XCTAssertFalse(frame.intersects(target), "\(container) slot \(index)")
                XCTAssertTrue(CGRect(origin: .zero, size: container).contains(frame))
            }
        }
    }

    func testHandbookShipsInEveryLanguage() throws {
        let topicPages = FiliusHelpTopic.allCases.map(\.handbookPage)
        for code in FiliusLocalization.supportedLanguageCodes {
            for page in topicPages + [.home, FiliusHandbookPage(page: "design"), FiliusHandbookPage(page: "interface")] {
                let url = try XCTUnwrap(page.fileURL(languageCode: code))
                XCTAssertTrue(url.path.contains("/Help/\(code)/\(page.page).html"), url.path)
                if let anchor = page.anchor {
                    XCTAssertEqual(url.fragment, anchor)
                    let html = try String(contentsOf: URL(fileURLWithPath: url.path), encoding: .utf8)
                    XCTAssertTrue(html.contains("id=\"\(anchor)\""), "\(code) \(anchor)")
                }
            }
        }
    }

    func testAppearanceRoundTripsAndUnknownValuesFollowTheSystem() throws {
        let data = try JSONEncoder().encode(TopologyAppPreferences(appearance: .dark))
        XCTAssertEqual(try JSONDecoder().decode(TopologyAppPreferences.self, from: data).appearance, .dark)
        for json in ["{}", "{\"appearance\":\"sepia\"}"] {
            XCTAssertEqual(try JSONDecoder().decode(TopologyAppPreferences.self, from: Data(json.utf8)).appearance, .system)
        }
    }
}
