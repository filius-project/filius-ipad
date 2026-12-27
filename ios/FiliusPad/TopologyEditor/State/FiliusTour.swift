import CoreGraphics
import Foundation

/// A place in the interface that the tour can point at.
enum FiliusTourTarget: Hashable {
    case devicePC
    case deviceSwitch
    case cableTool
    case simulateMode
    case documentMode
    case inspector
    case runtimeDevice
    case dataExchangeButton
    case dataExchangePanel
    case lens
    case moreMenu
    /// Sidebar devices the tour does not use.
    case otherDevice(TopologyNodeKind)
    /// An empty spot on the canvas where the next device goes.
    case slot(Int)
    case node(UUID)

    /// Free placement spots, as fractions of the canvas size.
    static let slotFractions: [CGPoint] = [
        CGPoint(x: 0.36, y: 0.36), CGPoint(x: 0.66, y: 0.36), CGPoint(x: 0.51, y: 0.62)
    ]

    static func slotCenter(_ index: Int, in size: CGSize) -> CGPoint {
        let fraction = slotFractions[min(max(index, 0), slotFractions.count - 1)]
        return CGPoint(x: size.width * fraction.x, y: size.height * fraction.y)
    }
}

/// The interactive tour: the learner builds a small network with the real controls and sends a ping.
/// It runs on a practice project, so the user's own project is neither changed nor saved.
enum FiliusTourStep: Int, CaseIterable {
    case welcome
    case firstPC
    case secondPC
    case networkSwitch
    case firstCable
    case secondCable
    case address
    case simulate
    case ping
    case dataExchange
    case lens
    case document
    case finish

    static let firstAddress = "192.168.0.10"
    static let secondAddress = "192.168.0.11"

    var next: FiliusTourStep? { FiliusTourStep(rawValue: rawValue + 1) }

    /// Moves on by itself once the action is done. The others leave time to look at the result.
    var advancesAutomatically: Bool {
        switch self {
        case .firstPC, .secondPC, .networkSwitch, .firstCable, .secondCable, .address, .simulate: true
        case .welcome, .ping, .dataExchange, .lens, .document, .finish: false
        }
    }

    var isAction: Bool { self != .welcome && self != .finish }

    func isDone(_ context: FiliusTourContext) -> Bool {
        switch self {
        case .welcome, .finish: true
        case .firstPC: context.pcIDs.count >= 1
        case .secondPC: context.pcIDs.count >= 2
        case .networkSwitch: context.switchID != nil
        case .firstCable: context.isConnected(pc: 0)
        case .secondCable: context.isConnected(pc: 1)
        case .address: context.address(ofPC: 1) == Self.secondAddress
        case .simulate: context.state.simulationPhase == .running
        case .ping: context.pingSucceeded
        case .dataExchange: context.isDataExchangeOpen
        case .lens: context.hasLens
        case .document: context.state.workspaceMode == .documentation && context.state.simulationPhase == .stopped
        }
    }

    /// What to point at now, and the localization key suffix of the matching instruction.
    func guidance(_ context: FiliusTourContext) -> (targets: [FiliusTourTarget], instruction: String?) {
        let state = context.state
        if isAction, isDone(context) {
            switch self {
            case .ping: return ([.runtimeDevice], "done")
            case .dataExchange: return ([.dataExchangePanel], "done")
            case .lens: return ([.lens], "done")
            default: return ([], "done")
            }
        }
        switch self {
        case .welcome:
            return ([], nil)
        case .firstPC, .secondPC:
            return state.activeTool == .place(.pc)
                ? ([.slot(self == .firstPC ? 0 : 1)], "place")
                : ([.devicePC], "pick")
        case .networkSwitch:
            return state.activeTool == .place(.networkSwitch) ? ([.slot(2)], "place") : ([.deviceSwitch], "pick")
        case .firstCable, .secondCable:
            let index = self == .firstCable ? 0 : 1
            guard state.activeTool == .connect else { return ([.cableTool], "pick") }
            guard let pending = state.pendingConnection else {
                return (context.pcTarget(index), "source")
            }
            return pending.sourceNodeID == context.switchID
                ? (context.pcTarget(index), "source")
                : (context.switchID.map { [.node($0)] } ?? [], "destination")
        case .address:
            return context.isInspectorOpen
                ? ([.inspector], "edit")
                : (context.pcTarget(1), "select")
        case .simulate:
            return ([.simulateMode], "tap")
        case .ping:
            return state.openedRuntimeDeviceID == nil
                ? (context.pcTarget(0), "open")
                : ([.runtimeDevice], "type")
        case .dataExchange:
            return ([.dataExchangeButton], "tap")
        case .lens:
            return ([.lens], "tap")
        case .document:
            return ([.documentMode], "tap")
        case .finish:
            return ([.moreMenu], nil)
        }
    }
}

/// Everything the tour needs to know to follow what the learner does.
struct FiliusTourContext {
    let state: TopologyEditorState
    var isInspectorOpen = false
    var isDataExchangeOpen = false
    var hasLens = false

    var pcIDs: [UUID] { state.graph.nodes.filter { $0.kind == .pc }.map(\.id) }
    var switchID: UUID? { state.graph.nodes.first { $0.kind == .networkSwitch }?.id }

    func pcTarget(_ index: Int) -> [FiliusTourTarget] {
        pcIDs.indices.contains(index) ? [.node(pcIDs[index])] : []
    }

    func isConnected(pc index: Int) -> Bool {
        guard pcIDs.indices.contains(index), let switchID else { return false }
        return state.graph.hasConnection(between: pcIDs[index], and: switchID)
    }

    func address(ofPC index: Int) -> String? {
        guard pcIDs.indices.contains(index) else { return nil }
        return state.runtimeDeviceConfigurations[pcIDs[index]]?.ipAddress
    }

    var pingSucceeded: Bool {
        guard let event = state.lastPingEvent, event.code == .pingSucceeded, pcIDs.count >= 2 else { return false }
        return event.detail?.contains("target=\(pcIDs[1].uuidString)") == true
    }
}
