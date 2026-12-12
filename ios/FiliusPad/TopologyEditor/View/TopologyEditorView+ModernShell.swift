import SwiftUI
import UIKit

/// Redesign Phase 1: floating glass chrome over a full-bleed canvas (Figma frame R1).
/// Every control calls the same handlers as the classic layout, and reuses its
/// accessibility identifiers. Compact widths keep the classic layout until Phase 6.
extension TopologyEditorView {
    /// The redesign is the default. UI tests stay on the classic layout unless they opt in.
    var usesClassicLayout: Bool {
        appPreferences.classicLayoutEnabled
            || (isUITesting && !ProcessInfo.processInfo.arguments.contains("-modern-layout"))
    }

    var showsClassicChrome: Bool {
        usesClassicLayout || !isRegularEditorLayout
    }

    var modernWorkspace: some View {
        ZStack {
            FiliusTheme.canvasBackground.ignoresSafeArea()

            if state.workspaceMode == .documentation && state.simulationPhase == .stopped {
                documentationWorkspace
                    .padding(.top, 72)
            } else {
                topologyCanvas
            }
        }
        .overlay(alignment: .top) {
            modernTopBar
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { modernTopBarHeight = $0 }
                .padding(.horizontal, 16)
                .padding(.top, 10)
        }
        .overlay(alignment: .leading) {
            if showsModernSidebar {
                modernDeviceSidebar
                    .padding(.leading, 16)
                    .transition(.move(edge: .leading).combined(with: .opacity))
            }
        }
        .overlay(alignment: .bottomLeading) {
            if isModernDesignCanvas {
                modernToolPill.padding(16)
            }
        }
        .overlay(alignment: .bottom) {
            if isModernCanvasVisible {
                // Centred, but never under the tool pill on a narrow screen.
                HStack(spacing: 0) {
                    Spacer(minLength: isModernDesignCanvas ? 196 : 16)
                    FiliusLensPill(lens: $layerLens)
                    Spacer(minLength: 16)
                }
                .padding(.bottom, 16)
            }
        }
        .overlay(alignment: .topTrailing) {
            if let layerLens, isModernCanvasVisible, regularInspectorNodeID == nil {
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
                    .padding(.trailing, 16)
                    // Below both toolbar rows in portrait, below the single row in landscape.
                    .padding(.top, modernTopBarHeight + 20)
                    .padding(.bottom, 16)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if state.simulationPhase == .running && appPreferences.showsVirtualClock {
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
        state.simulationPhase == .stopped && !isPersistenceBusy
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
                        Text(FiliusLocalization.plural("modern.document.devices", count: state.graph.nodes.count))
                            .font(.caption2)
                            .foregroundStyle(FiliusTheme.secondaryText)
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
                enabled: state.workspaceMode == .design && state.simulationPhase == .stopped,
                action: handleStartSimulation
            )
            modernModeButton(
                FiliusLocalization.t("modern.mode.document"),
                symbol: .document,
                identifier: "java.mode.documentation",
                selected: state.simulationPhase == .stopped && state.workspaceMode == .documentation,
                enabled: state.simulationPhase == .stopped
            ) {
                send(.setWorkspaceMode(mode: .documentation))
            }

            if state.simulationPhase == .running {
                Divider().frame(height: 24).padding(.horizontal, 4)
                Button(action: handleResetSimulation) {
                    Label(FiliusLocalization.t("menu.resetSimulation"), systemImage: "arrow.counterclockwise")
                }
                .buttonStyle(LabeledIconButtonStyle())
                .accessibilityIdentifier("runtime.control.reset")

                modernSpeedMenu

                TopologyPacketLossMomentaryControl(
                    isActive: state.networkRuntime.state.globalPacketLossEnabled,
                    isEnabled: true,
                    compact: false,
                    onPressingChanged: { enabled in
                        guard enabled != state.networkRuntime.state.globalPacketLossEnabled else { return }
                        send(.setGlobalPacketLoss(enabled: enabled))
                    }
                )
            }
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
        action: @escaping () -> Void
    ) -> some View {
        Button(action: afterLiveCommit(action)) {
            Label(title, systemImage: symbol.rawValue)
                .font(.subheadline.weight(selected ? .semibold : .medium))
                .lineLimit(1)
                .fixedSize()
                .foregroundStyle(selected ? FiliusTheme.brandRed : FiliusTheme.ink)
                .padding(.horizontal, 16)
                .frame(minHeight: 40)
                .background {
                    if selected {
                        RoundedRectangle(cornerRadius: FiliusTheme.Radius.node, style: .continuous)
                            .fill(Color.white.opacity(0.95))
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
            Button(FiliusLocalization.t("menu.settings"), systemImage: "gearshape") { isShowingProductSettings = true }
            Button(FiliusLocalization.t("menu.help"), systemImage: "questionmark.circle") { isShowingContextualHelp = true }
            Button(FiliusLocalization.t("menu.information"), systemImage: "info.circle") { isShowingProductInformation = true }
        } label: {
            Label(FiliusLocalization.t("menu.more"), systemImage: FiliusSymbol.more.rawValue)
                .labelStyle(.verticalIconAndTitle)
                .foregroundStyle(FiliusTheme.ink)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
        }
        .accessibilityIdentifier("java.menu.overflow")
    }

    private func resetModernZoom() {
        let scale = state.viewport.scale
        guard scale > 0, abs(scale - 1) > 0.001 else { return }
        send(.zoomCanvas(scaleDelta: 1 / scale, anchor: .zero))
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

            Button { setToolMode(.connect) } label: {
                Label(FiliusLocalization.t("palette.cable"), systemImage: FiliusSymbol.cable.rawValue)
            }
            .buttonStyle(LabeledIconButtonStyle(isSelected: state.activeTool == .connect))
            .accessibilityIdentifier("palette.tool.connect")
        }
        .padding(6)
        .filiusGlass(cornerRadius: FiliusTheme.Radius.pill)
    }
}
