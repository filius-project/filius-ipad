import SwiftUI
import UIKit

struct FiliusTourAnchorKey: PreferenceKey {
    static let defaultValue: [FiliusTourTarget: Anchor<CGRect>] = [:]

    static func reduce(value: inout [FiliusTourTarget: Anchor<CGRect>], nextValue: () -> [FiliusTourTarget: Anchor<CGRect>]) {
        value.merge(nextValue()) { _, new in new }
    }
}

extension View {
    /// Lets the interactive tour point at this control.
    func filiusTourAnchor(_ target: FiliusTourTarget) -> some View {
        anchorPreference(key: FiliusTourAnchorKey.self, value: .bounds) { [target: $0] }
    }
}

/// Finds a spot for the tour card that leaves the highlighted controls free.
enum FiliusTourCardPlacement {
    static func frame(card: CGSize, in container: CGSize, avoiding targets: [CGRect], margin: CGFloat = 16) -> CGRect {
        let maxX = max(margin, container.width - card.width - margin)
        let maxY = max(margin, container.height - card.height - margin)
        let centered = CGPoint(x: (container.width - card.width) / 2, y: (container.height - card.height) / 2)
        guard let main = targets.first else {
            return CGRect(origin: CGPoint(x: max(margin, centered.x), y: max(margin, centered.y)), size: card)
        }

        let gap: CGFloat = 28
        let xs = [main.maxX + gap, main.minX - gap - card.width, main.midX - card.width / 2, margin, centered.x, maxX]
        let ys = [main.maxY + gap, main.minY - gap - card.height, main.midY - card.height / 2, margin, centered.y, maxY]
        let obstacles = targets.map { $0.insetBy(dx: -14, dy: -14) }

        var best: (frame: CGRect, overlap: CGFloat, distance: CGFloat)?
        for x in xs {
            for y in ys {
                let origin = CGPoint(x: min(max(x, margin), maxX), y: min(max(y, margin), maxY))
                let frame = CGRect(origin: origin, size: card)
                let overlap = obstacles.reduce(CGFloat(0)) { sum, obstacle in
                    let part = frame.intersection(obstacle)
                    return part.isNull ? sum : sum + part.width * part.height
                }
                let distance = hypot(frame.midX - main.midX, frame.midY - main.midY)
                if let current = best,
                   overlap > current.overlap || (overlap == current.overlap && distance >= current.distance) {
                    continue
                }
                best = (frame, overlap, distance)
            }
        }
        return best?.frame ?? CGRect(origin: centered, size: card)
    }
}

/// The dimmed layer with holes: touches reach only the highlighted controls.
private struct FiliusTourScrimShape: Shape {
    let holes: [CGRect]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        // Reaches past the safe area, so the status bar strip is dimmed too.
        path.addRect(rect.insetBy(dx: -200, dy: -200))
        for hole in holes {
            path.addRoundedRect(in: hole, cornerSize: CGSize(width: 16, height: 16), style: .continuous)
        }
        return path
    }
}

private struct FiliusTourSpotlight: View {
    let rect: CGRect
    let reduceMotion: Bool

    @State private var pulses = false

    var body: some View {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
            .stroke(FiliusTourOverlay.accent, lineWidth: 4)
            .background {
                RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.black.opacity(0.6), lineWidth: 8)
            }
            .opacity(pulses ? 0.55 : 1)
            .frame(width: rect.width, height: rect.height)
            .position(x: rect.midX, y: rect.midY)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { pulses = true }
            }
    }
}

struct FiliusTourOverlay: View {
    static let accent = Color(hex: 0xF59E0B)

    let step: FiliusTourStep
    let context: FiliusTourContext
    let anchors: [FiliusTourTarget: Anchor<CGRect>]
    let onNext: () -> Void
    /// Performs the step for a learner who is stuck; gets the canvas size.
    let onPerform: (CGSize) -> Void
    let onEnd: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var cardSize = CGSize(width: 340, height: 220)

    private struct Progress: Hashable {
        let step: FiliusTourStep
        let isDone: Bool
    }

    var body: some View {
        let guidance = step.guidance(context)
        let isDone = step.isAction && step.isDone(context)
        GeometryReader { proxy in
            let rects = guidance.targets.compactMap { rect(for: $0, proxy: proxy) }
            // Last step: only look at the More menu.
            let holes = step == .finish ? [] : rects
            let card = FiliusTourCardPlacement.frame(card: cardSize, in: proxy.size, avoiding: rects)

            ZStack(alignment: .topLeading) {
                FiliusTourScrimShape(holes: rects)
                    .fill(Color.black.opacity(0.5), style: FillStyle(eoFill: true))
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)

                Color.clear
                    .contentShape(FiliusTourScrimShape(holes: holes), eoFill: true)
                    .onTapGesture {}
                    .accessibilityHidden(true)

                ForEach(Array(rects.enumerated()), id: \.offset) { _, rect in
                    FiliusTourSpotlight(rect: rect, reduceMotion: reduceMotion)
                }

                cardView(instruction: guidance.instruction, isDone: isDone, canvasSize: proxy.size)
                    .frame(width: min(340, proxy.size.width - 32))
                    .onGeometryChange(for: CGSize.self) { $0.size } action: { cardSize = $0 }
                    .position(x: card.midX, y: card.midY)
            }
            .animation(reduceMotion ? nil : .snappy(duration: 0.4), value: rects)
        }
        .task(id: Progress(step: step, isDone: isDone)) {
            guard isDone, step.advancesAutomatically else { return }
            // Long enough to notice the tick.
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled else { return }
            onNext()
        }
        .onAppear { announce(guidance.instruction) }
        .onChange(of: step) { _, _ in announce(guidance.instruction) }
        .onChange(of: guidance.instruction) { _, instruction in announce(instruction) }
    }

    private func rect(for target: FiliusTourTarget, proxy: GeometryProxy) -> CGRect? {
        switch target {
        case let .slot(index):
            let center = FiliusTourTarget.slotCenter(index, in: proxy.size)
            return CGRect(x: center.x - 55, y: center.y - 55, width: 110, height: 110)
        case let .node(id):
            // The canvas fills the same area as this overlay.
            guard let node = context.state.graph.node(withID: id) else { return nil }
            let center = context.state.viewport.worldToScreen(node.position)
            return CGRect(x: center.x - 44, y: center.y - 40, width: 88, height: 104)
        default:
            return anchors[target].map { proxy[$0].insetBy(dx: -6, dy: -6) }
        }
    }

    private var stepKey: String { "tour.guide.\(step)" }

    private func instructionText(_ suffix: String) -> String {
        suffix == "done" && step.advancesAutomatically
            ? FiliusLocalization.t("tour.guide.done")
            : FiliusLocalization.t("\(stepKey).\(suffix)", stepArgument)
    }

    /// Only the address steps have a placeholder; other formats ignore the argument.
    private var stepArgument: String { FiliusTourStep.secondAddress }

    private func cardView(instruction: String?, isDone: Bool, canvasSize: CGSize) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(FiliusLocalization.t("\(stepKey).title"))
                    .font(.headline)
                Spacer(minLength: 8)
                Text(verbatim: "\(step.rawValue + 1) / \(FiliusTourStep.allCases.count)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(FiliusTheme.secondaryText)
                    .accessibilityIdentifier("tour.progress")
            }
            Text(FiliusLocalization.t("\(stepKey).message", stepArgument))
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)

            if let instruction {
                Label {
                    Text(instructionText(instruction))
                        .font(.subheadline.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: isDone ? "checkmark.circle.fill" : "hand.tap.fill")
                        .foregroundStyle(isDone ? FiliusTheme.simulateGreen : Self.accent)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(FiliusTheme.ink.opacity(0.07), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .accessibilityIdentifier("tour.instruction")
            }

            HStack {
                if step != .finish {
                    Button(FiliusLocalization.t(step == .welcome ? "tour.guide.notNow" : "tour.guide.end"), action: onEnd)
                        .accessibilityIdentifier("tour.end")
                }
                Spacer(minLength: 8)
                if step.isAction && !isDone {
                    Button(FiliusLocalization.t("tour.guide.perform")) { onPerform(canvasSize) }
                        .accessibilityIdentifier("tour.perform")
                } else if !step.advancesAutomatically {
                    Button(action: onNext) {
                        // White on the blue button, dark on the lighter blue of dark mode.
                        Text(nextTitle).fontWeight(.semibold).foregroundStyle(FiliusTheme.panel)
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("tour.next")
                }
            }
            .font(.subheadline)
            .tint(FiliusTheme.link)
        }
        .foregroundStyle(FiliusTheme.ink)
        .padding(16)
        .background(FiliusTheme.panel, in: RoundedRectangle(cornerRadius: FiliusTheme.Radius.bar, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: FiliusTheme.Radius.bar, style: .continuous)
                .stroke(FiliusTheme.gridDot, lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.25), radius: 18, y: 8)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tour.card.\(step)")
    }

    private var nextTitle: String {
        switch step {
        case .welcome: FiliusLocalization.t("tour.guide.start")
        case .finish: FiliusLocalization.t("tour.guide.finishButton")
        default: FiliusLocalization.t("tour.guide.next")
        }
    }

    private func announce(_ instruction: String?) {
        guard UIAccessibility.isVoiceOverRunning else { return }
        let parts = [FiliusLocalization.t("\(stepKey).title"), instruction.map(instructionText)]
        UIAccessibility.post(notification: .announcement, argument: parts.compactMap { $0 }.joined(separator: ". "))
    }
}

// MARK: - Running the tour in the editor

extension TopologyEditorView {
    var tourContext: FiliusTourContext {
        FiliusTourContext(
            state: state,
            isInspectorOpen: designConfigurationNodeID != nil,
            isDataExchangeOpen: dataExchangeNodeID != nil,
            hasLens: layerLens != nil
        )
    }

    var canStartTour: Bool { state.simulationPhase == .stopped && !isTourActive }

    /// The new design gets the interactive tour. Classic keeps the short slide introduction.
    func startTour() {
        guard !showsClassicChrome else {
            isShowingGuidedTour = true
            return
        }
        guard canStartTour else { return }
        commitLiveDesignDraft()
        resetTourViewState()
        tourSavedPaletteCollapsed = isHardwarePaletteCollapsed
        tourSavedLens = layerLens
        isHardwarePaletteCollapsed = false
        layerLens = nil
        tourStep = .welcome
        onBeginTour()
    }

    func endTour() {
        guard isTourActive else { return }
        if state.simulationPhase == .running { send(.stopSimulation) }
        resetTourViewState()
        isHardwarePaletteCollapsed = tourSavedPaletteCollapsed
        layerLens = tourSavedLens
        completeGuidedTour()
        onEndTour()
    }

    private func resetTourViewState() {
        closeDesignConfiguration()
        connectionPortPickerNodeID = nil
        closeDataExchangePanel()
    }

    func advanceTour() {
        guard isTourActive else { return }
        guard let next = tourStep.next else {
            endTour()
            return
        }
        switch next {
        case .address:
            setToolMode(.select)
        case .simulate:
            closeDesignConfiguration()
        case .dataExchange:
            send(.closeRuntimeDevice)
        case .lens:
            closeDataExchangePanel()
        case .document:
            layerLens = nil
        default:
            break
        }
        tourStep = next
    }

    /// "Do it for me": the same editor actions the controls use.
    func performTourStep(canvasSize: CGSize) {
        guard isTourActive else { return }
        let context = tourContext
        switch tourStep {
        case .firstPC: placeTourNode(.pc, slot: 0, canvasSize: canvasSize)
        case .secondPC: placeTourNode(.pc, slot: 1, canvasSize: canvasSize)
        case .networkSwitch: placeTourNode(.networkSwitch, slot: 2, canvasSize: canvasSize)
        case .firstCable: connectTourPC(0, context: context)
        case .secondCable: connectTourPC(1, context: context)
        case .address:
            guard context.pcIDs.count > 1, let node = state.graph.node(withID: context.pcIDs[1]) else { return }
            closeDesignConfiguration()
            var draft = makeDesignConfigurationDraft(for: node)
            draft.ipAddress = FiliusTourStep.secondAddress
            designConfigurationDraft = draft
            designConfigurationNodeID = node.id
            saveDesignConfiguration(nodeID: node.id, closeAfterSave: false)
        case .simulate:
            handleStartSimulation()
        case .ping:
            guard let nodeID = context.pcIDs.first else { return }
            send(.openRuntimeDevice(nodeID: nodeID))
            send(.launchRuntimeProgram(nodeID: nodeID, program: .commandPrompt))
            send(.executePing(nodeID: nodeID, command: "ping \(FiliusTourStep.secondAddress)"))
        case .dataExchange:
            openDataExchangePanel()
        case .lens:
            layerLens = .network
        case .document:
            if state.simulationPhase == .running { handleStopSimulation() }
            send(.setWorkspaceMode(mode: .documentation))
        case .welcome, .finish:
            break
        }
    }

    private func placeTourNode(_ kind: TopologyNodeKind, slot: Int, canvasSize: CGSize) {
        let point = state.viewport.screenToWorld(FiliusTourTarget.slotCenter(slot, in: canvasSize))
        send(.placeNode(kind: kind, at: point, nodeID: UUID()))
    }

    private func connectTourPC(_ index: Int, context: FiliusTourContext) {
        guard context.pcIDs.indices.contains(index), let switchID = context.switchID else { return }
        if state.pendingConnection != nil { send(.cancelConnection) }
        setToolMode(.connect)
        connectFirstFreePort(of: context.pcIDs[index])
        connectFirstFreePort(of: switchID)
    }

    /// The tour skips the port picker: which port is used does not matter for the first network.
    func connectFirstFreePort(of nodeID: UUID) {
        guard let portID = state.graph.availablePortIDs(for: nodeID).first else { return }
        send(state.pendingConnection == nil
            ? .startConnection(nodeID: nodeID, portID: portID)
            : .completeConnection(nodeID: nodeID, portID: portID))
    }
}
