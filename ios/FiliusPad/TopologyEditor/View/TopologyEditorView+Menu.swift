import SwiftUI
import UIKit
import UniformTypeIdentifiers

extension TopologyEditorView {
    var mainMenu: some View {
        TopologyMainMenuView(
            simulationPhase: state.simulationPhase,
            workspaceMode: state.workspaceMode,
            simulationSpeed: appPreferences.simulationSpeed,
            globalPacketLossEnabled: state.networkRuntime.state.globalPacketLossEnabled,
            isPersistenceBusy: isPersistenceBusy,
            canUndo: undoCoordinator.canUndo,
            canRedo: undoCoordinator.canRedo,
            showsProtocolApplicationBuilder: appPreferences.experimentalProtocolApplicationsEnabled,
            onSimulationSpeedChanged: { appPreferences.setSimulationSpeed(percent: $0) },
            onGlobalPacketLossChanged: { enabled in
                guard enabled != state.networkRuntime.state.globalPacketLossEnabled else {
                    return
                }
                send(.setGlobalPacketLoss(enabled: enabled))
            },
            onNewProject: requestNewProject,
            onOpenProject: { isImportingFiliusProject = true },
            onSaveProject: prepareFiliusProjectExport,
            onUndo: undoCoordinator.undo,
            onRedo: undoCoordinator.redo,
            onEnterDocumentation: { send(.setWorkspaceMode(mode: .documentation)) },
            onEnterDesign: { send(.setWorkspaceMode(mode: .design)) },
            onStartSimulation: handleStartSimulation,
            onStopSimulation: handleStopSimulation,
            onResetSimulation: handleResetSimulation,
            onShowProtocolApplicationBuilder: {
                guard appPreferences.experimentalProtocolApplicationsEnabled else { return }
                isShowingProtocolApplicationBuilder = true
            },
            onExportDetailedReport: prepareDetailedReportExport,
            onShowHelp: { isShowingContextualHelp = true },
            onShowInformation: { isShowingProductInformation = true },
            onShowSettings: { isShowingProductSettings = true }
        )
    }

    var keyboardCommandLayer: some View {
        Group {
            commandButton(.newProject, key: "n", modifiers: .command)
            commandButton(.openProject, key: "o", modifiers: .command)
            commandButton(.saveProject, key: "s", modifiers: .command)
            commandButton(.undo, key: "z", modifiers: .command)
            commandButton(.redo, key: "z", modifiers: [.command, .shift])
            commandButton(.deleteSelection, key: .delete, modifiers: [])
            commandButton(.designMode, key: "1", modifiers: .command)
            commandButton(.simulationMode, key: "2", modifiers: .command)
            commandButton(.documentationMode, key: "3", modifiers: .command)
            commandButton(.cancel, key: .escape, modifiers: [])
        }
        .frame(width: 1, height: 1)
        .opacity(0.001)
        .accessibilityHidden(true)
    }

    func commandButton(
        _ command: EditorCommand,
        key: KeyEquivalent,
        modifiers: EventModifiers
    ) -> some View {
        Button { route(command) } label: { Color.clear.frame(width: 1, height: 1) }
            .keyboardShortcut(key, modifiers: modifiers)
    }

    func route(_ command: EditorCommand) {
        guard !isPersistenceBusy, !isTourActive else { return }
        switch command {
        case .newProject:
            guard state.simulationPhase == .stopped else { return }
            requestNewProject()
        case .openProject:
            guard state.simulationPhase == .stopped else { return }
            isImportingFiliusProject = true
        case .saveProject:
            guard state.simulationPhase == .stopped else { return }
            prepareFiliusProjectExport()
        case .undo:
            guard state.simulationPhase == .stopped else { return }
            // Same path as the toolbar button: a pending inspector edit lands first.
            afterLiveCommit(undoCoordinator.undo, thenReloadDraft: true)()
        case .redo:
            guard state.simulationPhase == .stopped else { return }
            afterLiveCommit(undoCoordinator.redo, thenReloadDraft: true)()
        case .deleteSelection:
            guard state.simulationPhase == .stopped else { return }
            if state.workspaceMode == .documentation {
                send(.deleteSelectedDocumentationItem)
            } else {
                send(.deleteSelection)
            }
        case .designMode:
            if state.simulationPhase == .running { handleStopSimulation() }
            send(.setWorkspaceMode(mode: .design))
        case .simulationMode:
            guard state.simulationPhase == .stopped else { return }
            handleStartSimulation()
        case .documentationMode:
            if state.simulationPhase == .running { handleStopSimulation() }
            send(.setWorkspaceMode(mode: .documentation))
        case .cancel:
            if state.pendingConnection != nil {
                send(.cancelConnection)
            } else {
                connectionPortPickerNodeID = nil
            }
        }
    }

    func deleteNodeFromContextMenu(_ nodeID: UUID) {
        guard state.simulationPhase == .stopped, !isTourActive else { return }
        send(.selectSingleNode(nodeID: nodeID))
        send(.deleteSelection)
    }

    func startConnectionFromContextMenu(_ nodeID: UUID) {
        guard state.simulationPhase == .stopped else { return }
        setToolMode(.connect)
        connectionPortPickerNodeID = nodeID
    }

    func configureLANRemoteLinkController() {
        lanRemoteLinkController.onConnectionStateChange = { nodeID, connectionState in
            send(.setLANRemoteLinkConnectionState(nodeID: nodeID, connectionState: connectionState))
        }
        lanRemoteLinkController.onFrameReceived = { nodeID, frame in
            guard state.simulationPhase == .running else { return false }
            var snapshot = state
            guard snapshot.networkRuntime.receiveLANRemoteLinkFrame(frame, nodeID: nodeID) else {
                return false
            }
            state = snapshot
            flushLANRemoteLinkOutboundFrames()
            reconcileLANRemoteLinks()
            return true
        }
    }

    func reconcileLANRemoteLinks() {
        guard TopologyRemoteLinkLANReleaseGate.current.isEnabled else {
            lanRemoteLinkController.stopAll()
            return
        }
        guard scenePhase == .active, state.simulationPhase == .running else {
            lanRemoteLinkController.stopAll()
            return
        }
        let endpoints = TopologyRemoteLinkLANReleaseGate.current.endpointConfigurations(
            nodes: state.graph.nodes,
            configurationsByNodeID: state.remoteLinkConfigurationsByNodeID
        )
        lanRemoteLinkController.reconcile(endpoints: endpoints)
    }

    func flushLANRemoteLinkOutboundFrames() {
        guard TopologyRemoteLinkLANReleaseGate.current.isEnabled else { return }
        for outbound in state.networkRuntime.claimLANRemoteLinkOutboundFrames() {
            lanRemoteLinkController.send(outbound.frame, from: outbound.nodeID) { result in
                send(.completeLANRemoteLinkOutboundFrame(
                    nodeID: outbound.nodeID,
                    transmissionID: outbound.transmissionID,
                    result: result
                ))
            }
        }
    }
}
