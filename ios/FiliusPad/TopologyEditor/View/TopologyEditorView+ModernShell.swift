import SwiftUI
import UIKit

/// Redesign Phase 1: floating glass chrome over a full-bleed canvas (Figma frame R1).
/// Every control calls the same handlers as the classic layout, and reuses its
/// accessibility identifiers. Narrow windows (Split View, Slide Over) stack the bars (Phase 6).
extension TopologyEditorView {
    /// The redesign is the default. UI tests stay on the classic layout unless they opt in.
    var usesClassicLayout: Bool {
        appPreferences.classicLayoutEnabled
            || (isUITesting && !ProcessInfo.processInfo.arguments.contains("-modern-layout"))
    }

    var showsClassicChrome: Bool {
        usesClassicLayout
    }

    var modernWorkspace: some View {
        ZStack {
            FiliusTheme.canvasBackground.ignoresSafeArea()

            if state.workspaceMode == .documentation && state.simulationPhase == .stopped {
                documentationWorkspace
                    // Below both toolbar rows in portrait, below the single row in landscape.
                    .padding(.top, modernTopBarHeight + 14)
            } else {
                topologyCanvas
            }
        }
        .overlay(alignment: .top) {
            modernTopBar
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { modernTopBarHeight = $0 }
                .padding(.horizontal, 16)
                .padding(.top, 10)
        }
        .overlay(alignment: .leading) {
            if showsModernSidebar {
                modernDeviceSidebar
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .padding(.leading, 16)
                    .transition(.move(edge: .leading).combined(with: .opacity))
            }
        }
        .overlay(alignment: .bottomLeading) {
            if isModernDesignCanvas {
                modernToolPill.dynamicTypeSize(...DynamicTypeSize.xxxLarge).padding(16)
            }
        }
        .overlay(alignment: .bottom) {
            if isModernCanvasVisible && dataExchangeNodeID == nil {
                // Centred, but never under the tool pill on a narrow screen.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 0) {
                        Spacer(minLength: isModernDesignCanvas ? 196 : 16)
                        FiliusLensPill(lens: lensBinding).filiusHelpMenu(.lens) { itemHelpTopic = $0 }.filiusTourAnchor(.lens)
                        Spacer(minLength: 16)
                    }
                    // Narrow window: scrolls, and sits above the tool pill.
                    ScrollView(.horizontal, showsIndicators: false) {
                        FiliusLensPill(lens: lensBinding).filiusHelpMenu(.lens) { itemHelpTopic = $0 }.filiusTourAnchor(.lens).padding(.horizontal, 16).padding(.vertical, 6)
                    }
                    .padding(.bottom, isModernDesignCanvas ? 76 : 0)
                }
                .padding(.bottom, 16)
                // Centred on the visible network when a device sits beside it.
                .padding(.trailing, showsDockedRuntimeDevice ? dockedRuntimeDeviceWidth + 16 : 0)
            }
        }
        .overlay(alignment: .topTrailing) {
            if let layerLens, isModernCanvasVisible, regularInspectorNodeID == nil, !showsDockedRuntimeDevice {
                FiliusLensHint(lens: layerLens)
                    .padding(.trailing, 16)
                    .padding(.top, modernTopBarHeight + 20)
                    .transition(.opacity)
            }
        }
        .overlay(alignment: .trailing) {
            if let nodeID = regularInspectorNodeID {
                designDeviceEditor(for: nodeID, presentation: .liveInspector)
                    .frame(width: 360)
                    .frame(maxHeight: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: FiliusTheme.Radius.bar, style: .continuous))
                    .filiusGlass()
                    .filiusTourAnchor(.inspector)
                    .padding(.trailing, 16)
                    // Below both toolbar rows in portrait, below the single row in landscape.
                    .padding(.top, modernTopBarHeight + 20)
                    .padding(.bottom, 16)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .overlay(alignment: .bottomTrailing) {
            // Narrow windows show the time in the project chip only.
            if state.simulationPhase == .running && appPreferences.showsVirtualClock && dataExchangeNodeID == nil
                && isRegularEditorLayout && !showsDockedRuntimeDevice {
                TopologyVirtualClockStatusView(
                    currentTimeMilliseconds: state.networkRuntime.state.currentTimeMilliseconds,
                    speed: appPreferences.simulationSpeed
                )
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .filiusGlass(cornerRadius: FiliusTheme.Radius.button)
                .padding(16)
            }
        }
        .overlay(alignment: .bottom) {
            if let nodeID = dataExchangeNodeID, state.simulationPhase == .running {
                modernDataExchangePanel(nodeID: nodeID)
                    .filiusTourAnchor(.dataExchangePanel)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .overlay(alignment: .trailing) {
            // The device beside the network: the lens, packets and cables stay visible while you work.
            if showsDockedRuntimeDevice, let nodeID = state.openedRuntimeDeviceID {
                runtimeDeviceSheet(for: nodeID)
                    .id(nodeID)
                    .frame(width: dockedRuntimeDeviceWidth)
                    .frame(maxHeight: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: FiliusTheme.Radius.bar, style: .continuous))
                    .shadow(color: FiliusTheme.shadow.opacity(0.18), radius: 12, y: 4)
                    .filiusTourAnchor(.runtimeDevice)
                    .padding(.trailing, 16)
                    .padding(.top, modernTopBarHeight + 20)
                    .padding(.bottom, 16)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
                    .accessibilityIdentifier("runtime.device.docked")
            }
        }
        .overlayPreferenceValue(FiliusTourAnchorKey.self) { anchors in
            if isTourActive {
                FiliusTourOverlay(
                    step: tourStep,
                    context: tourContext,
                    anchors: anchors,
                    onNext: advanceTour,
                    onPerform: performTourStep,
                    onEnd: endTour
                )
            }
        }
        .animation(.easeInOut(duration: 0.25), value: showsDockedRuntimeDevice)
        .animation(.easeInOut(duration: 0.25), value: dataExchangeNodeID)
        .animation(.easeInOut(duration: 0.2), value: regularInspectorNodeID)
        .animation(.easeInOut(duration: 0.2), value: layerLens)
        .animation(.easeInOut(duration: 0.2), value: isHardwarePaletteCollapsed)
        .onChange(of: state.selectedNodeIDs) { _, _ in
            handleRegularInspectorSelectionChange()
        }
    }

    /// The glass inspector has no Save button: valid edits are written to the
    /// project on Return, after a short pause, and before any toolbar action.
    func commitLiveDesignDraft() {
        guard !showsClassicChrome,
              let nodeID = designConfigurationNodeID,
              hasUnsavedDesignConfiguration
        else { return }
        saveDesignConfiguration(nodeID: nodeID, closeAfterSave: false)
    }

    func afterLiveCommit(_ action: @escaping () -> Void, thenReloadDraft: Bool = false) -> () -> Void {
        {
            commitLiveDesignDraft()
            action()
            if thenReloadDraft, !showsClassicChrome, let nodeID = designConfigurationNodeID {
                switchDesignConfiguration(to: nodeID)
            }
        }
    }

    /// A device can sit beside the network in the new design when the window is wide enough.
    var canDockRuntimeDevice: Bool {
        !showsClassicChrome && modernWorkspaceWidth >= 760
    }

    /// With no choice made, a device opens beside the network while a lens is on.
    var isRuntimeDeviceDocked: Bool {
        canDockRuntimeDevice && (isTourActive || (runtimeDeviceDockPreference ?? (layerLens != nil)))
    }

    var showsDockedRuntimeDevice: Bool {
        guard isRuntimeDeviceDocked, state.simulationPhase == .running,
              let nodeID = state.openedRuntimeDeviceID
        else { return false }
        return state.graph.containsNode(id: nodeID)
    }

    var dockedRuntimeDeviceWidth: CGFloat {
        min(max(modernWorkspaceWidth * 0.46, 360), 560)
    }

    func toggleRuntimeDeviceDock() {
        runtimeDeviceDockPreference = !isRuntimeDeviceDocked
    }

    /// Turning the lens off keeps an open device where it is.
    private var lensBinding: Binding<FiliusLayer?> {
        Binding(
            get: { layerLens },
            set: { newValue in
                if newValue == nil, runtimeDeviceDockPreference == nil, showsDockedRuntimeDevice {
                    runtimeDeviceDockPreference = true
                }
                layerLens = newValue
            }
        )
    }

    private var isModernCanvasVisible: Bool {
        !(state.workspaceMode == .documentation && state.simulationPhase == .stopped)
    }

    private var isModernDesignCanvas: Bool {
        state.workspaceMode == .design && state.simulationPhase == .stopped
    }

    private var showsModernSidebar: Bool {
        isModernDesignCanvas && !isHardwarePaletteCollapsed
    }

    private var modernCanEditProject: Bool {
        state.simulationPhase == .stopped && !isPersistenceBusy && !isTourActive
    }

    // MARK: - Top bar

    private var modernTopBar: some View {
        // Landscape fits one row; portrait puts the mode switch on a second row.
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 12) {
                modernDocumentToolbar
                Spacer(minLength: 0)
                modernModeSwitch
                Spacer(minLength: 0)
                modernActionToolbar
            }
            VStack(spacing: 10) {
                HStack(alignment: .top, spacing: 12) {
                    modernDocumentToolbar
                    Spacer(minLength: 0)
                    modernActionToolbar
                }
                modernModeSwitch
            }
            // Narrow window: three rows, the toolbar scrolls, the modes stack icon over text.
            VStack(spacing: 8) {
                HStack(spacing: 0) {
                    modernDocumentToolbar
                    Spacer(minLength: 0)
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    modernActionToolbar.padding(.vertical, 6)
                }
                ViewThatFits(in: .horizontal) {
                    modernModeSwitch
                    modernModeSwitch.labelStyle(.verticalIconAndTitle)
                }
            }
        }
    }

    private var modernDocumentToolbar: some View {
        HStack(spacing: 4) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { isHardwarePaletteCollapsed.toggle() }
            } label: {
                Label(FiliusLocalization.t("modern.toolbar.devices"), systemImage: FiliusSymbol.sidebar.rawValue)
            }
            .buttonStyle(LabeledIconButtonStyle(isSelected: false))
            .disabled(!isModernDesignCanvas)
            .accessibilityIdentifier("palette.toggle")

            Menu {
                Button(FiliusLocalization.t("menu.new"), systemImage: "doc.badge.plus", action: requestNewProject)
                    .disabled(!modernCanEditProject)
                Button(FiliusLocalization.t("menu.open"), systemImage: "folder") { isImportingFiliusProject = true }
                    .disabled(!modernCanEditProject)
                Button(FiliusLocalization.t("menu.save"), systemImage: "square.and.arrow.down", action: afterLiveCommit(prepareFiliusProjectExport))
                    .disabled(!modernCanEditProject)
            } label: {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(FiliusLocalization.t("modern.document.title"))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(FiliusTheme.ink)
                        if state.simulationPhase == .running {
                            Text(FiliusLocalization.t(
                                isSimulationPaused ? "modern.document.paused" : "modern.document.running",
                                Self.simulationClockText(state.networkRuntime.state.currentTimeMilliseconds)
                            ))
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(isSimulationPaused ? FiliusTheme.secondaryText : FiliusTheme.simulateGreen)
                            .accessibilityIdentifier("modern.document.simulationStatus")
                        } else {
                            Text(FiliusLocalization.plural("modern.document.devices", count: state.graph.nodes.count))
                                .font(.caption2)
                                .foregroundStyle(FiliusTheme.secondaryText)
                        }
                    }
                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(FiliusTheme.secondaryText)
                }
                .padding(.trailing, 8)
                .frame(minHeight: FiliusExperienceTokens.minimumHitSize)
            }
            .accessibilityIdentifier("modern.document.menu")
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .filiusGlass()
    }

    private var modernModeSwitch: some View {
        HStack(spacing: 2) {
            modernModeButton(
                FiliusLocalization.t("modern.mode.design"),
                symbol: .design,
                identifier: "runtime.control.stop",
                selected: state.simulationPhase == .stopped && state.workspaceMode == .design,
                enabled: state.simulationPhase == .running || state.workspaceMode != .design
            ) {
                state.simulationPhase == .running ? handleStopSimulation() : send(.setWorkspaceMode(mode: .design))
            }
            modernModeButton(
                FiliusLocalization.t("modern.mode.simulate"),
                symbol: .simulate,
                identifier: "runtime.control.start",
                selected: state.simulationPhase == .running,
                // Starting the simulation also leaves Document mode, so it is reachable from both.
                enabled: state.simulationPhase == .stopped,
                filledTint: FiliusTheme.simulateGreen,
                action: handleStartSimulation
            )
            .filiusTourAnchor(.simulateMode)
            modernModeButton(
                FiliusLocalization.t("modern.mode.document"),
                symbol: .document,
                identifier: "java.mode.documentation",
                selected: state.simulationPhase == .stopped && state.workspaceMode == .documentation,
                enabled: state.simulationPhase == .running || state.workspaceMode != .documentation
            ) {
                // Go straight from Simulate to Document: stop the simulation first, like Build does.
                if state.simulationPhase == .running { handleStopSimulation() }
                send(.setWorkspaceMode(mode: .documentation))
            }
            .filiusTourAnchor(.documentMode)
        }
        .padding(4)
        .filiusGlass()
        .disabled(isPersistenceBusy)
    }

    private func modernModeButton(
        _ title: String,
        symbol: FiliusSymbol,
        identifier: String,
        selected: Bool,
        enabled: Bool,
        filledTint: Color? = nil,
        action: @escaping () -> Void
    ) -> some View {
        let filled = selected ? filledTint : nil
        return Button(action: afterLiveCommit(action)) {
            Label(title, systemImage: symbol.rawValue)
                .font(.subheadline.weight(selected ? .semibold : .medium))
                .lineLimit(1)
                .fixedSize()
                .foregroundStyle(filled != nil ? Color.white : selected ? FiliusTheme.brandRed : FiliusTheme.ink)
                .padding(.horizontal, 16)
                .frame(minHeight: 40)
                .background {
                    if let filled {
                        RoundedRectangle(cornerRadius: FiliusTheme.Radius.node, style: .continuous).fill(filled)
                    } else if selected {
                        RoundedRectangle(cornerRadius: FiliusTheme.Radius.node, style: .continuous)
                            .fill(FiliusTheme.panel.opacity(0.95))
                            .shadow(color: FiliusTheme.shadow.opacity(0.08), radius: 3, y: 2)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // A selected mode is not a disabled control: keep its full colour.
        .allowsHitTesting(enabled)
        .accessibilityIdentifier(identifier)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var modernSpeedMenu: some View {
        Menu {
            ForEach([25, 50, 100, 200, 400], id: \.self) { percent in
                Button {
                    appPreferences.setSimulationSpeed(percent: percent)
                } label: {
                    if appPreferences.simulationSpeed.percent == percent {
                        Label("\(percent)%", systemImage: "checkmark")
                    } else {
                        Text("\(percent)%")
                    }
                }
            }
        } label: {
            VStack(spacing: 3) {
                Text("\(appPreferences.simulationSpeed.percent) %")
                    .font(.system(size: 14, weight: .semibold).monospacedDigit())
                Text(FiliusLocalization.t("modern.toolbar.speed"))
                    .font(.system(size: 11, weight: .semibold))
            }
            .fixedSize()
            .foregroundStyle(FiliusTheme.ink)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(FiliusLocalization.t("menu.simulationSpeed"))
        .accessibilityValue(appPreferences.simulationSpeed.accessibilityValue)
        .accessibilityIdentifier("simulation.speed.menu")
    }

    private var modernActionToolbar: some View {
        HStack(spacing: 2) {
            if isModernDesignCanvas, let selectedNode, selectedNode.kind == .router, state.selectedNodeIDs.count == 1 {
                Menu { routerInterfaceMenuItems(for: selectedNode) } label: {
                    Label(FiliusLocalization.t("ui.38b9db2a96c2"), systemImage: "point.3.filled.connected.trianglepath.dotted")
                        .labelStyle(.verticalIconAndTitle)
                        .foregroundStyle(FiliusTheme.ink)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .contentShape(Rectangle())
                }
                .accessibilityIdentifier("router.interfaces.menu")
            }
            if isModernDesignCanvas && (!state.selectedNodeIDs.isEmpty || !state.selectedLinkIDs.isEmpty) {
                Button(role: .destructive) { send(.deleteSelection) } label: {
                    Label(FiliusLocalization.t("ui.ffa5a8a7e21d"), systemImage: "trash")
                }
                .buttonStyle(LabeledIconButtonStyle())
                .accessibilityIdentifier("topology.selection.delete")
                Divider().frame(height: 30)
            }

            if state.simulationPhase == .running {
                modernSimulationControls
            } else {
                modernEditControls
            }

            Button(action: afterLiveCommit(prepareFiliusProjectExport)) {
                Label(FiliusLocalization.t("modern.toolbar.share"), systemImage: FiliusSymbol.share.rawValue)
            }
            .buttonStyle(LabeledIconButtonStyle())
            .disabled(!modernCanEditProject)
            .accessibilityIdentifier("modern.toolbar.share")

            modernMoreMenu
        }
        .padding(4)
        .filiusGlass()
    }

    @ViewBuilder
    private var modernEditControls: some View {
        Button(action: afterLiveCommit(undoCoordinator.undo, thenReloadDraft: true)) {
            Label(FiliusLocalization.t("menu.undo"), systemImage: FiliusSymbol.undo.rawValue)
        }
        .buttonStyle(LabeledIconButtonStyle())
        .disabled(!modernCanEditProject || !undoCoordinator.canUndo)
        .accessibilityIdentifier("java.menu.undo")

        Button(action: afterLiveCommit(undoCoordinator.redo, thenReloadDraft: true)) {
            Label(FiliusLocalization.t("menu.redo"), systemImage: FiliusSymbol.redo.rawValue)
        }
        .buttonStyle(LabeledIconButtonStyle())
        .disabled(!modernCanEditProject || !undoCoordinator.canRedo)
        .accessibilityIdentifier("java.menu.redo")

        Divider().frame(height: 30)

        Button(action: resetModernZoom) {
            VStack(spacing: 3) {
                Text("\(Int((state.viewport.scale * 100).rounded())) %")
                    .font(.system(size: 14, weight: .semibold).monospacedDigit())
                Text(FiliusLocalization.t("modern.toolbar.zoom"))
                    .font(.system(size: 11, weight: .semibold))
            }
            .foregroundStyle(FiliusTheme.ink)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
        }
        .buttonStyle(.plain)
        .accessibilityHint(FiliusLocalization.t("modern.toolbar.zoom.hint"))
        .accessibilityIdentifier("modern.toolbar.zoom")
    }

    @ViewBuilder
    private var modernSimulationControls: some View {
        Button(action: toggleSimulationPause) {
            Label(
                FiliusLocalization.t(isSimulationPaused ? "modern.simulation.resume" : "modern.simulation.pause"),
                systemImage: (isSimulationPaused ? FiliusSymbol.resume : FiliusSymbol.pause).rawValue
            )
        }
        .buttonStyle(LabeledIconButtonStyle(isSelected: isSimulationPaused))
        .accessibilityIdentifier("modern.simulation.pause")

        modernSpeedMenu

        Button(action: handleResetSimulation) {
            Label(FiliusLocalization.t("modern.simulation.reset"), systemImage: "arrow.counterclockwise")
        }
        .buttonStyle(LabeledIconButtonStyle())
        .accessibilityLabel(FiliusLocalization.t("menu.resetSimulation"))
        .accessibilityIdentifier("runtime.control.reset")

        Button {
            dataExchangeNodeID == nil ? openDataExchangePanel() : closeDataExchangePanel()
        } label: {
            Label(FiliusLocalization.t("ui.69c4593fb91f"), systemImage: FiliusSymbol.dataExchange.rawValue)
        }
        .buttonStyle(LabeledIconButtonStyle(isSelected: dataExchangeNodeID != nil))
        .accessibilityIdentifier("modern.simulation.dataExchange")
        .filiusTourAnchor(.dataExchangeButton)

        TopologyPacketLossMomentaryControl(
            isActive: state.networkRuntime.state.globalPacketLossEnabled,
            isEnabled: true,
            compact: false,
            vertical: true,
            onPressingChanged: { enabled in
                guard enabled != state.networkRuntime.state.globalPacketLossEnabled else { return }
                send(.setGlobalPacketLoss(enabled: enabled))
            }
        )

        Divider().frame(height: 30)
    }

    /// 00:42 for the first hour, then 1:02:03.
    static func simulationClockText(_ milliseconds: UInt64) -> String {
        let seconds = milliseconds / 1000
        let (h, m, s) = (seconds / 3600, seconds / 60 % 60, seconds % 60)
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%02d:%02d", m, s)
    }

    private var modernMoreMenu: some View {
        Menu {
            Button(FiliusLocalization.t("menu.new"), systemImage: "doc.badge.plus", action: requestNewProject)
                .disabled(!modernCanEditProject)
            Button(FiliusLocalization.t("menu.open"), systemImage: "folder") { isImportingFiliusProject = true }
                .disabled(!modernCanEditProject)
            Divider()
            Button(FiliusLocalization.t("menu.save"), systemImage: "square.and.arrow.down", action: afterLiveCommit(prepareFiliusProjectExport))
                .disabled(!modernCanEditProject)
            Menu {
                Button(FiliusLocalization.t("modern.menu.exportProject"), systemImage: "shippingbox", action: afterLiveCommit(prepareFiliusProjectExport))
                    .disabled(!modernCanEditProject)
                Button(FiliusLocalization.t("modern.menu.exportImage"), systemImage: "photo", action: afterLiveCommit(prepareDocumentationImageExport))
                Button(FiliusLocalization.t("modern.menu.exportPDF"), systemImage: "doc.richtext", action: afterLiveCommit(prepareDocumentationPDFExport))
                Button(FiliusLocalization.t("menu.exportDetailedReport"), systemImage: "doc.text", action: afterLiveCommit(prepareDetailedReportExport))
                    .accessibilityIdentifier("report.detailed.export")
            } label: {
                Label(FiliusLocalization.t("modern.menu.export"), systemImage: "square.and.arrow.up")
            }
            if appPreferences.experimentalProtocolApplicationsEnabled {
                Button(FiliusLocalization.t("menu.protocolBuilder"), systemImage: "hammer") {
                    isShowingProtocolApplicationBuilder = true
                }
                .disabled(!modernCanEditProject)
            }
            Divider()
            Picker(selection: $appPreferences.appearance) {
                ForEach(FiliusAppearance.allCases) { mode in
                    Label(mode.localizedTitle, systemImage: mode.systemImage).tag(mode)
                }
            } label: {
                Label(FiliusLocalization.t("settings.appearance.mode"), systemImage: appPreferences.appearance.systemImage)
            }
            .pickerStyle(.menu)
            .accessibilityIdentifier("modern.menu.appearance")
            Button(FiliusLocalization.t("menu.settings"), systemImage: "gearshape") { isShowingProductSettings = true }
            Button(FiliusLocalization.t("menu.help"), systemImage: "questionmark.circle") { isShowingContextualHelp = true }
            Button(FiliusLocalization.t("handbook.title"), systemImage: "book.closed") { isShowingHandbook = true }
                .accessibilityIdentifier("modern.menu.handbook")
            Button(FiliusLocalization.t("menu.information"), systemImage: "info.circle") { isShowingProductInformation = true }
        } label: {
            Label(FiliusLocalization.t("menu.more"), systemImage: FiliusSymbol.more.rawValue)
                .labelStyle(.verticalIconAndTitle)
                .foregroundStyle(FiliusTheme.ink)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .contentShape(Rectangle())
        }
        .accessibilityIdentifier("java.menu.overflow")
        .filiusTourAnchor(.moreMenu)
    }

    private func resetModernZoom() {
        let scale = state.viewport.scale
        guard scale > 0, abs(scale - 1) > 0.001 else { return }
        send(.zoomCanvas(scaleDelta: 1 / scale, anchor: .zero))
    }

    // MARK: - Data exchange panel (Figma R2)

    func openDataExchangePanel() {
        // The selected device, else the first computer that has already sent something.
        let endpoints = state.graph.nodes.filter { $0.kind.isPCClassEndpoint }
        dataExchangeNodeID = state.selectedNodeIDs.first(where: { id in state.graph.node(withID: id) != nil })
            ?? endpoints.first(where: { !state.networkRuntime.packetCaptureTabs(nodeID: $0.id).isEmpty })?.id
            ?? endpoints.first?.id ?? state.graph.nodes.first?.id
    }

    func closeDataExchangePanel() {
        dataExchangeNodeID = nil
        TopologyCableHighlightCenter.shared.clear()
    }

    private var dataExchangeDevices: [TopologyNode] {
        state.graph.nodes
            .filter { $0.kind != .unsupported && $0.kind != .remoteLink && !$0.ports.isEmpty }
            .sorted { state.displayLabel(for: $0).localizedStandardCompare(state.displayLabel(for: $1)) == .orderedAscending }
    }

    private func modernDataExchangePanel(nodeID: UUID) -> some View {
        let runtime = state.networkRuntime
        let deviceName = state.graph.node(withID: nodeID).map { state.displayLabel(for: $0) } ?? ""
        return TopologyLayeredExchangeWindow(
            tabs: runtime.packetCaptureTabs(nodeID: nodeID),
            rows: runtime.packetCaptureMessageRows(nodeID: nodeID),
            packetLayerPath: { identity, localOnly in
                state.networkRuntime.packetLayerPath(identity: identity, localNodeID: localOnly ? nodeID : nil)
            },
            onReset: { send(.resetRuntimePacketCapture(nodeID: nil, interfaceID: nil)) },
            onExport: { interfaceID in preparePacketCaptureExport(nodeID: nodeID, interfaceID: interfaceID) },
            onClose: closeDataExchangePanel,
            modernStyle: true,
            modernAccessory: AnyView(
                Menu {
                    ForEach(dataExchangeDevices) { node in
                        Button(state.displayLabel(for: node)) { dataExchangeNodeID = node.id }
                    }
                } label: {
                    HStack(spacing: 3) {
                        Text(deviceName).font(.footnote.weight(.semibold))
                        Image(systemName: "chevron.down").font(.caption2.weight(.semibold))
                    }
                    .foregroundStyle(FiliusTheme.ink)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .accessibilityLabel(FiliusLocalization.t("exchange.device"))
                .accessibilityValue(deviceName)
                .accessibilityIdentifier("runtime.packet-exchange.device")
            ),
            modernCollapsed: dataExchangeSize == 0,
            onSelectPacket: { row in
                guard let row else { return TopologyCableHighlightCenter.shared.clear() }
                let path = state.networkRuntime.packetLayerPath(identity: row.exchangeIdentity)
                TopologyCableHighlightCenter.shared.show(
                    TopologyFramePathHighlight.cableEndpoints(in: path.steps),
                    revealNetwork: false,
                    durationSeconds: 3600
                )
            }
        )
        // A new device starts with a fresh selection and filter.
        .id(nodeID)
        .frame(maxWidth: .infinity)
        .containerRelativeFrame(.vertical) { height, _ in
            switch dataExchangeSize {
            case 0: return 84
            case 2: return height * 0.72
            default: return min(420, height * 0.42)
            }
        }
        .overlay(alignment: .top) { dataExchangeGrabber }
        .animation(.snappy, value: dataExchangeSize)
        .background(FiliusTheme.panel.opacity(0.78), in: RoundedRectangle(cornerRadius: 30, style: .continuous))
        .filiusGlass(cornerRadius: 30)
        .padding(.horizontal, 12)
        .padding(.bottom, 12)
    }

    /// Drag up or down to resize the panel; tap to cycle header only, normal, tall.
    private var dataExchangeGrabber: some View {
        Capsule()
            .fill(FiliusTheme.secondaryText.opacity(0.45))
            .frame(width: 44, height: 5)
            .padding(.vertical, 6)
            .padding(.horizontal, 30)
            .frame(height: 44)
            .contentShape(Rectangle())
            .padding(.vertical, -13.5)
            .gesture(
                DragGesture(minimumDistance: 8).onEnded { drag in
                    let step = drag.translation.height < 0 ? 1 : -1
                    dataExchangeSize = min(2, max(0, dataExchangeSize + step))
                }
            )
            .onTapGesture { dataExchangeSize = (dataExchangeSize + 1) % 3 }
            .accessibilityElement()
            .accessibilityLabel(FiliusLocalization.t("exchange.resize"))
            .accessibilityValue(FiliusLocalization.t("exchange.resize.\(dataExchangeSize)"))
            .accessibilityAdjustableAction { direction in
                dataExchangeSize = min(2, max(0, dataExchangeSize + (direction == .increment ? 1 : -1)))
            }
            .accessibilityIdentifier("runtime.packet-exchange.resize")
    }

    // MARK: - Sidebar and tool pill

    private static let modernSidebarDevices: [(kind: TopologyNodeKind, titleKey: String, symbol: String, identifier: String)] = [
        (.pc, "palette.pc", "desktopcomputer", "palette.tool.place.pc"),
        (.notebook, "palette.notebook", "laptopcomputer", "palette.tool.place.notebook"),
        (.networkSwitch, "palette.switch", "rectangle.connected.to.line.below", "palette.tool.place.switch"),
        (.router, "palette.router", "wifi.router", "palette.tool.place.router"),
        (.gateway, "palette.gateway", "globe", "palette.tool.place.gateway"),
        (.remoteLink, "palette.remoteLink", "point.3.connected.trianglepath.dotted", "palette.tool.place.remote-link"),
    ]

    private var modernDeviceSidebar: some View {
        VStack(spacing: 4) {
            ForEach(Self.modernSidebarDevices, id: \.identifier) { device in
                modernSidebarTile(device.kind, title: FiliusLocalization.t(device.titleKey), symbol: device.symbol, identifier: device.identifier)
                    .filiusHelpMenu(FiliusHelpTopic(kind: device.kind) ?? .pc) { itemHelpTopic = $0 }
                    .filiusTourAnchor(device.kind == .pc ? .devicePC : device.kind == .networkSwitch ? .deviceSwitch : .otherDevice(device.kind))
            }
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 8)
        .filiusGlass(cornerRadius: 26)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("palette.toolbar")
    }

    private func modernSidebarTile(_ kind: TopologyNodeKind, title: String, symbol: String, identifier: String) -> some View {
        let mode = TopologyEditorToolMode.place(kind)
        let selected = state.activeTool == mode
        return Button { setToolMode(mode) } label: {
            VStack(spacing: 3) {
                Image(systemName: symbol)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(selected ? Color.white : FiliusTheme.ink)
                    .frame(width: 36, height: 36)
                    .background(
                        selected ? FiliusTheme.brandRed : FiliusTheme.ink.opacity(0.07),
                        in: RoundedRectangle(cornerRadius: FiliusTheme.Radius.tile, style: .continuous)
                    )
                Text(title)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(FiliusTheme.secondaryText)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
            }
            .frame(width: 72)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onDrag {
            handlePaletteDragPrepared(kind)
            return NSItemProvider(object: kind.rawValue as NSString)
        }
        .accessibilityLabel(title)
        .accessibilityIdentifier(identifier)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var modernToolPill: some View {
        HStack(spacing: 4) {
            Button { setToolMode(.select) } label: {
                Label(FiliusLocalization.t("palette.select"), systemImage: FiliusSymbol.select.rawValue)
            }
            .buttonStyle(LabeledIconButtonStyle(isSelected: state.activeTool == .select))
            .accessibilityIdentifier("palette.tool.select")
            .filiusHelpMenu(.select) { itemHelpTopic = $0 }

            Button { setToolMode(.connect) } label: {
                Label(FiliusLocalization.t("palette.cable"), systemImage: FiliusSymbol.cable.rawValue)
            }
            .buttonStyle(LabeledIconButtonStyle(isSelected: state.activeTool == .connect))
            .accessibilityIdentifier("palette.tool.connect")
            .filiusHelpMenu(.cable) { itemHelpTopic = $0 }
            .filiusTourAnchor(.cableTool)
        }
        .padding(6)
        .filiusGlass(cornerRadius: FiliusTheme.Radius.pill)
    }
}
