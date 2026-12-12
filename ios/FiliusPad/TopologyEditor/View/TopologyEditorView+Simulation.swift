import SwiftUI
import UIKit
import UniformTypeIdentifiers

extension TopologyEditorView {
    func handleStartSimulation() {
        undoCoordinator.removeAllActions()
        send(.setSimulationSpeed(percent: appPreferences.simulationSpeed.percent))
        send(.setDetailedProtocolBehavior(enabled: appPreferences.detailedProtocolBehaviorEnabled))
        send(.setProgressiveCommandOutput(enabled: true))
        send(.startSimulation)
    }

    func handleStopSimulation() {
        send(.stopSimulation)
    }

    func handleResetSimulation() {
        send(.setSimulationSpeed(percent: appPreferences.simulationSpeed.percent))
        send(.setDetailedProtocolBehavior(enabled: appPreferences.detailedProtocolBehaviorEnabled))
        send(.resetSimulation)
        if isSimulationPaused { toggleSimulationPause() }
    }

    func toggleSimulationPause() {
        guard state.simulationPhase == .running else { return }
        isSimulationPaused.toggle()
        isSimulationPaused ? stopSimulationTickLoop() : startSimulationTickLoopIfNeeded()
    }

    func handlePaletteDragPrepared(_ kind: TopologyNodeKind) {
        guard state.simulationPhase == .stopped, state.workspaceMode == .design else {
            return
        }

        send(.setInteractionMode(mode: "paletteDrag:start:\(kind.rawValue)"))
    }

    func handlePaletteDrop(items: [String], location: CGPoint) -> Bool {
        guard state.simulationPhase == .stopped, state.workspaceMode == .design else {
            return false
        }

        guard let first = items.first,
              let kind = TopologyNodeKind(rawValue: first),
              kind != .unsupported
        else {
            send(.setInteractionMode(mode: "paletteDrag:invalidPayload"))
            return false
        }

        send(.setActiveTool(mode: .place(kind)))
        send(.setInteractionMode(mode: "paletteDrag:drop:\(kind.rawValue)"))
        handleCanvasTap(location)
        return true
    }

    func handleSimulationPhaseChange(_ phase: TopologySimulationPhase) {
        isSimulationPaused = false
        if phase == .stopped { closeDataExchangePanel() }
        switch phase {
        case .running:
            startSimulationTickLoopIfNeeded()
        case .stopped:
            stopSimulationTickLoop()
        }
    }

    func startSimulationTickLoopIfNeeded() {
        switch simulationClockDriver.start() {
        case let .started(token):
            simulationTickTask = Task {
                await simulationTickLoop(token: token)
            }
        case .alreadyRunning:
            return
        case .generationExhausted:
            simulationTickTask = nil
        }
    }

    func stopSimulationTickLoop() {
        simulationClockDriver.stop()
        simulationTickTask?.cancel()
        simulationTickTask = nil
    }

    func simulationTickLoop(token: TopologySimulationClockDriver.Token) async {
        while !Task.isCancelled {
            do {
                try await Task.sleep(nanoseconds: TopologySimulationSpeed.wallClockPulseNanoseconds)
            } catch {
                break
            }

            if Task.isCancelled {
                break
            }

            let acceptedPulse = await MainActor.run { () -> Bool in
                guard state.simulationPhase == .running else {
                    return false
                }

                switch simulationClockDriver.pulseDecision(
                    token: token,
                    speed: appPreferences.simulationSpeed,
                    currentVirtualTimeMilliseconds: state.networkRuntime.state.currentTimeMilliseconds
                ) {
                case let .advance(pulse):
                    send(.simulationTick(step: pulse.stepMilliseconds))
                    return true
                case .inactive:
                    return false
                case .overflow:
                    send(
                        .simulationFault(
                            code: "simulationClockOverflow",
                            message: FiliusLocalization.t("runtime.clock.overflow")
                        )
                    )
                    send(.stopSimulation)
                    return false
                }
            }
            if !acceptedPulse {
                break
            }
        }

        await MainActor.run {
            guard simulationClockDriver.activeToken == token else {
                return
            }
            simulationClockDriver.stop()
            simulationTickTask = nil
        }
    }
}
