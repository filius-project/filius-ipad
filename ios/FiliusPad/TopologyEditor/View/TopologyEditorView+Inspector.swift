import SwiftUI
import UIKit
import UniformTypeIdentifiers

extension TopologyEditorView {
    @ViewBuilder
    func connectionPortPicker(for nodeID: UUID) -> some View {
        if let node = state.graph.node(withID: nodeID) {
            let availablePortIDs = Set(state.graph.availablePortIDs(for: nodeID))
            TopologyConnectionPortPickerSheet(
                node: node,
                availablePortIDs: availablePortIDs,
                isSourceSelection: state.pendingConnection == nil,
                onSelect: { portID in
                    if state.pendingConnection == nil {
                        send(.startConnection(nodeID: nodeID, portID: portID))
                    } else {
                        send(.completeConnection(nodeID: nodeID, portID: portID))
                    }
                    connectionPortPickerNodeID = nil
                },
                onCancel: {
                    connectionPortPickerNodeID = nil
                }
            )
            .presentationDetents([.medium])
        }
    }

    @ViewBuilder
    func designDeviceSheet(for nodeID: UUID) -> some View {
        designDeviceEditor(for: nodeID, presentation: .sheet)
            .presentationDetents([.medium, .large])
    }

    @ViewBuilder
    func designDeviceEditor(
        for nodeID: UUID,
        presentation: TopologyDesignDeviceConfigurationEditor.Presentation
    ) -> some View {
        if let node = state.graph.node(withID: nodeID) {
            TopologyDesignDeviceConfigurationEditor(
                node: node,
                draft: designConfigurationDraftBinding(for: node),
                availableSSIDs: availableDesignSSIDs,
                portDetails: designPortDetails(for: node),
                presentation: presentation,
                onSave: presentation == .liveInspector
                    ? commitLiveDesignDraft
                    : { saveDesignConfiguration(nodeID: nodeID, closeAfterSave: presentation == .sheet) },
                onCancel: presentation == .liveInspector
                    ? { commitLiveDesignDraft(); closeDesignConfiguration() }
                    : closeDesignConfiguration
            )
            .id(nodeID)
        }
    }

    var availableDesignSSIDs: [String] {
        state.graph.nodes
            .filter { $0.kind == .networkSwitch }
            .map { switchNode in
                state.switchConfigurationsByNodeID[switchNode.id]?.ssid
                    ?? TopologySwitchConfiguration.defaultConfiguration(nodeID: switchNode.id).ssid
            }
            .sorted()
    }

    func requestDesignConfiguration(for nodeID: UUID) {
        guard let node = state.graph.node(withID: nodeID), node.kind != .unsupported else {
            return
        }
        guard designConfigurationNodeID != nodeID else {
            return
        }
        if hasUnsavedDesignConfiguration {
            pendingConfigurationSelection = PendingConfigurationSelection(nodeID: nodeID)
            isShowingUnsavedConfigurationAlert = true
        } else {
            switchDesignConfiguration(to: nodeID)
        }
    }

    func handleRegularInspectorSelectionChange() {
        // The glass layout has no Configure button: selecting a device opens its inspector.
        let opensOnSelection = !showsClassicChrome && state.activeTool == .select && state.simulationPhase == .stopped
        guard designConfigurationNodeID != nil || opensOnSelection else { return }
        let targetNodeID: UUID?
        if state.selectedNodeIDs.count == 1,
           let selectedNodeID = state.selectedNodeIDs.first,
           let node = state.graph.node(withID: selectedNodeID),
           node.kind != .unsupported {
            targetNodeID = selectedNodeID
        } else {
            targetNodeID = nil
        }
        guard targetNodeID != designConfigurationNodeID else { return }
        commitLiveDesignDraft()
        if hasUnsavedDesignConfiguration {
            pendingConfigurationSelection = PendingConfigurationSelection(nodeID: targetNodeID)
            isShowingUnsavedConfigurationAlert = true
        } else {
            switchDesignConfiguration(to: targetNodeID)
        }
    }

    func switchDesignConfiguration(to nodeID: UUID?) {
        pendingConfigurationSelection = nil
        isShowingUnsavedConfigurationAlert = false
        guard let nodeID, let node = state.graph.node(withID: nodeID), node.kind != .unsupported else {
            closeDesignConfiguration()
            return
        }
        let draft = makeDesignConfigurationDraft(for: node)
        designConfigurationNodeID = nodeID
        designConfigurationDraft = draft
        designConfigurationBaseline = draft
    }

    func closeDesignConfiguration() {
        designConfigurationNodeID = nil
        designConfigurationDraft = nil
        designConfigurationBaseline = nil
        pendingConfigurationSelection = nil
        isShowingUnsavedConfigurationAlert = false
    }

    var hasUnsavedDesignConfiguration: Bool {
        guard let draft = designConfigurationDraft,
              let baseline = designConfigurationBaseline
        else {
            return false
        }
        return draft != baseline
    }

    func makeDesignConfigurationDraft(for node: TopologyNode) -> TopologyDesignDeviceConfigurationDraft {
        let interfaceConfigurations = node.ports.map { port in
            let configuration = state.runtimeInterfaceConfigurations[
                TopologyRuntimeInterfaceKey(nodeID: node.id, portID: port.id)
            ] ?? TopologyRuntimeInterfaceDefaults.configurations(for: node)
                .first(where: { $0.0.portID == port.id })?.1
                ?? TopologyRuntimeInterfaceConfiguration(
                    ipAddress: "192.168.0.10",
                    subnetMask: "255.255.255.0"
                )
            return TopologyDesignInterfaceConfiguration(
                id: port.id,
                ipAddress: configuration.ipAddress,
                subnetMask: configuration.subnetMask
            )
        }
        let deviceConfiguration = state.runtimeDeviceConfigurations[node.id]
            ?? defaultDesignDeviceConfiguration(for: node, interfaces: interfaceConfigurations)
        return TopologyDesignDeviceConfigurationDraft(
            node: node,
            deviceConfiguration: deviceConfiguration,
            interfaceConfigurations: node.kind == .router || node.kind == .gateway
                ? interfaceConfigurations
                : [],
            switchConfiguration: state.switchConfigurationsByNodeID[node.id]
                ?? (node.kind == .networkSwitch ? .defaultConfiguration(nodeID: node.id) : nil),
            remoteLinkConfiguration: state.remoteLinkConfigurationsByNodeID[node.id]
                ?? (node.kind == .remoteLink ? .defaultConfiguration(nodeID: node.id) : nil),
            hostWirelessConfiguration: state.hostWirelessConfigurationsByNodeID[node.id]
                ?? TopologyHostWirelessConfiguration(),
            availableSSIDs: availableDesignSSIDs
        )
    }

    func designConfigurationDraftBinding(for node: TopologyNode) -> Binding<TopologyDesignDeviceConfigurationDraft> {
        Binding(
            get: {
                if let draft = designConfigurationDraft, draft.nodeID == node.id {
                    return draft
                }
                return makeDesignConfigurationDraft(for: node)
            },
            set: { designConfigurationDraft = $0 }
        )
    }

    func saveDesignConfiguration(nodeID: UUID, closeAfterSave: Bool) {
        guard let node = state.graph.node(withID: nodeID),
              let draft = designConfigurationDraft,
              draft.nodeID == nodeID,
              draft.isValid(for: node, availableSSIDs: availableDesignSSIDs)
        else {
            return
        }
        send(
            .saveDesignDeviceConfiguration(
                nodeID: nodeID,
                displayName: draft.displayName,
                hostLabelPolicy: node.kind.isPCClassEndpoint ? draft.hostLabelPolicy : nil,
                deviceConfiguration: draft.deviceConfiguration(for: node),
                interfaceConfigurations: draft.interfaceConfigurations,
                switchConfiguration: draft.switchConfiguration(for: node),
                remoteLinkConfiguration: draft.remoteLinkConfiguration(for: node),
                hostWirelessConfiguration: draft.hostWirelessConfiguration(for: node)
            )
        )
        guard state.lastValidationError == nil else { return }
        designConfigurationBaseline = draft
        if closeAfterSave {
            closeDesignConfiguration()
        }
    }

    func saveAndApplyPendingConfigurationSelection() {
        guard let pendingConfigurationSelection,
              let currentNodeID = designConfigurationNodeID
        else { return }
        saveDesignConfiguration(nodeID: currentNodeID, closeAfterSave: false)
        guard !hasUnsavedDesignConfiguration else { return }
        switchDesignConfiguration(to: pendingConfigurationSelection.nodeID)
    }

    func discardAndApplyPendingConfigurationSelection() {
        switchDesignConfiguration(to: pendingConfigurationSelection?.nodeID)
    }

    func keepEditingCurrentConfiguration() {
        pendingConfigurationSelection = nil
        isShowingUnsavedConfigurationAlert = false
        if let currentNodeID = designConfigurationNodeID {
            send(.selectSingleNode(nodeID: currentNodeID))
        }
    }

    func designPortDetails(for node: TopologyNode) -> [TopologyDesignPortDetail] {
        node.ports.enumerated().map { index, port in
            let connectedLink = state.graph.links.first { link in
                (link.sourceNodeID == node.id && link.sourcePortID == port.id)
                    || (link.targetNodeID == node.id && link.targetPortID == port.id)
            }

            let role: String
            if node.kind == .gateway {
                role = index == 0 ? "WAN" : "LAN"
            } else if node.kind == .router {
                role = "Konfigurierbar"
            } else if node.kind == .remoteLink {
                role = "Lokales Netz"
            } else {
                role = "Netzwerkanschluss"
            }

            var connectionDescription = "Nicht verbunden"
            if let connectedLink {
                let peerNodeID = connectedLink.sourceNodeID == node.id
                    ? connectedLink.targetNodeID
                    : connectedLink.sourceNodeID
                let peerPortID = connectedLink.sourceNodeID == node.id
                    ? connectedLink.targetPortID
                    : connectedLink.sourcePortID
                if let peerNode = state.graph.node(withID: peerNodeID) {
                    let peerPort = peerNode.ports.first(where: { $0.id == peerPortID })?.label ?? "Port"
                    connectionDescription = "\(peerNode.displayName) · \(peerPort)"
                }
            }

            return TopologyDesignPortDetail(
                id: port.id,
                role: role,
                isOccupied: connectedLink != nil,
                connectionDescription: connectionDescription
            )
        }
    }

    func defaultDesignDeviceConfiguration(
        for node: TopologyNode,
        interfaces: [TopologyDesignInterfaceConfiguration]
    ) -> TopologyRuntimeDeviceConfiguration? {
        switch node.kind {
        case .pc, .notebook:
            return TopologyRuntimeDeviceConfiguration(
                ipAddress: "192.168.0.10",
                subnetMask: "255.255.255.0"
            )
        case .gateway:
            guard let wan = interfaces.first else {
                return nil
            }
            return TopologyRuntimeDeviceConfiguration(
                ipAddress: wan.ipAddress,
                subnetMask: wan.subnetMask
            )
        case .router, .networkSwitch, .remoteLink, .unsupported:
            return nil
        }
    }
}
