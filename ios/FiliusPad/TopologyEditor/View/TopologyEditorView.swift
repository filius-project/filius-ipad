import SwiftUI
import UIKit
import UniformTypeIdentifiers

enum TopologyRemoteLinkLANReleaseGate {
    struct Policy {
        let isEnabled: Bool

        var selectableTransportModes: [TopologyRemoteLinkTransportMode] {
            isEnabled ? TopologyRemoteLinkTransportMode.allCases : [.inProject]
        }

        func endpointConfigurations(
            nodes: [TopologyNode],
            configurationsByNodeID: [UUID: TopologyRemoteLinkConfiguration]
        ) -> [TopologyRemoteLinkLANEndpointConfiguration] {
            guard isEnabled else { return [] }
            return nodes.compactMap { node -> TopologyRemoteLinkLANEndpointConfiguration? in
                guard node.kind == .remoteLink,
                      node.ports.first?.isOccupied == true,
                      let configuration = configurationsByNodeID[node.id],
                      configuration.isEnabled,
                      configuration.transportMode == .localNetwork
                else { return nil }
                return TopologyRemoteLinkLANEndpointConfiguration(
                    nodeID: node.id,
                    endpointName: "\(node.displayName)-\(node.id.uuidString.prefix(6))",
                    linkCode: configuration.pairIdentifier,
                    role: configuration.lanRole,
                    listenPort: configuration.lanPort,
                    joinMethod: configuration.lanJoinMethod,
                    remoteHost: configuration.lanRemoteHost,
                    remotePort: configuration.lanRemotePort
                )
            }
        }
    }

    static let disabled = Policy(isEnabled: false)
    static let current = Policy(isEnabled: _isDebugAssertConfiguration())
}

struct TopologyEditorView: View {
    @Environment(\.undoManager) var systemUndoManager
    @Environment(\.scenePhase) var scenePhase

    @Binding var state: TopologyEditorState
    @Binding var appPreferences: TopologyAppPreferences
    let isPersistenceBusy: Bool
    let stateReplacementGeneration: UInt64
    let onExternalStateReplacement: (TopologyEditorState) -> Void
    let onRestoreAppPreferences: () -> Void
    /// The interactive tour runs on a practice project that the app swaps in and out.
    var isTourActive = false
    var onBeginTour: () -> Void = {}
    var onEndTour: () -> Void = {}

    @State var activeNodeDragTranslations: [UUID: CGSize] = [:]
    @State var activeDocumentationDragTranslations: [UUID: CGSize] = [:]
    @State var nodeDragInFlight = false
    @State var documentationDragInFlight = false
    /// Frame of the item when the current resize drag began.
    @State var documentationResizeStartFrame: (itemID: UUID, frame: CGRect)?
    @State var isHardwarePaletteCollapsed = false
    @State var modernTopBarHeight: CGFloat = 60
    /// The layer lens is view state: it changes no project data and adds no undo step.
    @State var layerLens: FiliusLayer?
    @State var simulationTickTask: Task<Void, Never>?
    /// View-only pause: the tick loop stops while the simulation stays running.
    @State var isSimulationPaused = false
    /// Redesign: the device whose data exchange fills the bottom panel.
    @State var dataExchangeNodeID: UUID?
    /// 0 header only, 1 normal, 2 tall.
    @State var dataExchangeSize = 1
    @State var simulationClockDriver = TopologySimulationClockDriver()
    @State var designConfigurationNodeID: UUID?
    @State var designConfigurationDraft: TopologyDesignDeviceConfigurationDraft?
    @State var designConfigurationBaseline: TopologyDesignDeviceConfigurationDraft?
    @State var pendingConfigurationSelection: PendingConfigurationSelection?
    @State var isShowingUnsavedConfigurationAlert = false
    @State var isRegularEditorLayout = true
    /// nil follows the lens: with a lens on, a device opens beside the network instead of full screen.
    @State var runtimeDeviceDockPreference: Bool?
    @State var modernWorkspaceWidth: CGFloat = 0
    @State var connectionPortPickerNodeID: UUID?
    @State var pendingRouterPortRemoval: RouterPortRemovalItem?
    @State var isImportingFiliusProject = false
    @State var pendingProjectReplacement: PendingProjectReplacement?
    @State var filiusExportSession: FiliusProjectExportSession?
    // Explicit Java-compatible archive entries are session data, never native autosave data.
    @State var filiusSupplementalArchiveEntries: [String: Data] = [:]
    @State var filiusOpaqueContent: TopologyFLSOpaqueContent = .empty
    @State var documentationEditorItemID: UUID?
    @State var isExportingDocumentationImage = false
    @State var documentationImageDocument: TopologyPNGFileDocument?
    @State var isExportingDocumentationPDF = false
    @State var documentationPDFDocument: TopologyPDFFileDocument?
    @State var isExportingDetailedReport = false
    @State var detailedReportDocument: TopologyTextFileDocument?
    @State var isExportingPacketCapture = false
    @State var packetCaptureDocument: TopologyTextFileDocument?
    @State var projectFileNotice: ProjectFileNotice?
    @State var isShowingContextualHelp = false
    @State var isShowingProductInformation = false
    @State var isShowingProductSettings = false
    @State var isShowingProtocolApplicationBuilder = false
    @State var isShowingGuidedTour = false
    @State var isShowingWhatsNew = false
    @State var itemHelpTopic: FiliusHelpTopic?
    @State var isShowingHandbook = false
    @State var tourStep: FiliusTourStep = .welcome
    @State var tourSavedLens: FiliusLayer?
    @State var tourSavedPaletteCollapsed = false
    @StateObject var undoCoordinator = TopologyEditorUndoCoordinator()
    @StateObject var lanRemoteLinkController = TopologyRemoteLinkLANController()
    @ObservedObject var cableHighlights = TopologyCableHighlightCenter.shared

    let canvasWorldBounds = CGRect(x: -10_000, y: -10_000, width: 20_000, height: 20_000)

    enum EditorCommand {
        case newProject
        case openProject
        case saveProject
        case undo
        case redo
        case deleteSelection
        case designMode
        case simulationMode
        case documentationMode
        case cancel
    }

    var body: some View {
        editorContent
    }

    var editorContent: some View {
        editorPresentation
    }

    var editorPresentation: some View {
        editorBase
        .modifier(
            TopologyEditorPersistencePresentationModifier(
                isImportingProject: $isImportingFiliusProject,
                exportSession: $filiusExportSession,
                onImport: handleFiliusProjectImport,
                onExport: handleFiliusProjectExport,
                onCleanupExport: cleanupFiliusProjectExport
            )
        )
        .modifier(
            TopologyEditorTextExportPresentationModifier(
                isExportingDocumentationImage: $isExportingDocumentationImage,
                documentationImageDocument: documentationImageDocument,
                onDocumentationImageExport: handleDocumentationImageExport,
                isExportingDocumentationPDF: $isExportingDocumentationPDF,
                documentationPDFDocument: documentationPDFDocument,
                onDocumentationPDFExport: handleDocumentationPDFExport,
                isExportingDetailedReport: $isExportingDetailedReport,
                detailedReportDocument: detailedReportDocument,
                onDetailedReportExport: handleDetailedReportExport,
                isExportingPacketCapture: $isExportingPacketCapture,
                packetCaptureDocument: packetCaptureDocument,
                onPacketCaptureExport: handlePacketCaptureExport,
                notice: $projectFileNotice
            )
        )
        .onAppear(perform: handleViewAppear)
        .onChange(of: state.simulationPhase) { _, newPhase in
            handleSimulationPhaseChange(newPhase)
        }
        .onChange(of: stateReplacementGeneration, handleStateReplacement)
        .onChange(of: scenePhase) { _, _ in reconcileLANRemoteLinks() }
        .onChange(of: cableHighlights.revealRequestCount) { _, _ in
            // "Show on network" in the packet view closes the device view so the canvas highlight is visible.
            if state.openedRuntimeDeviceID != nil {
                send(.closeRuntimeDevice)
            }
        }
        .onChange(of: appPreferences.experimentalProtocolApplicationsEnabled) { _, enabled in
            if !enabled {
                isShowingProtocolApplicationBuilder = false
            }
        }
        .onChange(of: appPreferences.simulationSpeed) { _, newSpeed in
            send(.setSimulationSpeed(percent: newSpeed.percent))
        }
        .onChange(of: appPreferences.detailedProtocolBehaviorEnabled) { _, enabled in
            send(.setDetailedProtocolBehavior(enabled: enabled))
        }
        .onDisappear(perform: handleViewDisappear)
    }


    var editorBase: some View {
        VStack(spacing: 0) {
            if showsClassicChrome {
                mainMenu
                    .zIndex(2)
            }

            if isPersistenceBusy {
                Text(FiliusLocalization.t("persistence.restore.inProgress"))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color.black.opacity(0.8))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.yellow.opacity(0.55))
                    .accessibilityIdentifier("persistence.restore.inProgress")
            }

            if state.isRecoveryNoticeVisible {
                recoveryNoticeBanner
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(FiliusExperienceTokens.javaPanelSurface)
            }

            GeometryReader { proxy in
                Group {
                    if showsClassicChrome {
                        editorWorkspace(width: proxy.size.width)
                    } else {
                        modernWorkspace
                    }
                }
                    .onAppear {
                        isRegularEditorLayout = !usesCompactEditorLayout(width: proxy.size.width)
                        modernWorkspaceWidth = proxy.size.width
                    }
                    .onChange(of: proxy.size.width) { _, width in
                        isRegularEditorLayout = !usesCompactEditorLayout(width: width)
                        modernWorkspaceWidth = width
                    }
            }
        }
        .background(FiliusExperienceTokens.javaPanelSurface)
        // The redesign follows the Appearance setting; classic was drawn for light only.
        .preferredColorScheme(showsClassicChrome ? .light : appPreferences.appearance.colorScheme)
        .background {
            FiliusWindowAppearance(style: showsClassicChrome ? .light : appPreferences.appearance.interfaceStyle)
                .frame(width: 0, height: 0)
                .accessibilityHidden(true)
        }
        .allowsHitTesting(!isPersistenceBusy)
        .overlay(alignment: .topLeading) {
            if isUITesting {
                TopologyDebugOverlayView(state: state)
                    .overlay {
                        Color.clear
                            .accessibilityElement()
                            .accessibilityIdentifier("debug.overlay")
                    }
                    .opacity(0.001)
                    .allowsHitTesting(false)
            }
        }
        .overlay(alignment: .topLeading) {
            keyboardCommandLayer
        }
        .sheet(isPresented: $isShowingProtocolApplicationBuilder) {
            TopologyProtocolApplicationBuilderView(
                definitions: state.sortedProtocolApplicationDefinitions,
                onCreate: { send(.createProtocolApplication(definition: $0)) },
                onUpdate: { send(.updateProtocolApplication(definition: $0)) },
                onDelete: { send(.deleteProtocolApplication(definitionID: $0)) },
                onClose: { isShowingProtocolApplicationBuilder = false }
            )
            .presentationDetents([.large])
        }
        .sheet(isPresented: $isShowingContextualHelp) {
            TopologyContextualHelpSheet(context: currentHelpContext)
                .presentationDetents([.medium, .large])
        }
        .modifier(FiliusHelpPresentation(topic: $itemHelpTopic, isShowingHandbook: $isShowingHandbook))
        .sheet(isPresented: $isShowingProductInformation) {
            TopologyProductInformationSheet(metadata: .current())
                .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $isShowingProductSettings) {
            TopologyProductSettingsSheet(
                preferences: $appPreferences,
                canShowGuidedTour: showsClassicChrome || canStartTour,
                onShowGuidedTour: {
                    isShowingProductSettings = false
                    Task { @MainActor in
                        await Task.yield()
                        startTour()
                    }
                },
                onRestoreDefaults: onRestoreAppPreferences
            )
            .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $isShowingGuidedTour) {
            TopologyGuidedTourView(
                classicLayoutEnabled: $appPreferences.classicLayoutEnabled,
                onSkip: completeGuidedTour,
                onComplete: completeGuidedTour
            )
            .interactiveDismissDisabled()
        }
        .sheet(isPresented: $isShowingWhatsNew) {
            FiliusWhatsNewView(
                classicLayoutEnabled: $appPreferences.classicLayoutEnabled,
                onDone: markWhatsNewSeen
            )
            .interactiveDismissDisabled()
        }
        .fullScreenCover(item: runtimeDeviceSheetBinding) { item in
            runtimeDeviceSheet(for: item.id)
        }
        .sheet(item: designDeviceSheetBinding) { item in
            designDeviceSheet(for: item.id)
        }
        .alert(
            FiliusLocalization.t("inspector.unsaved.title"),
            isPresented: $isShowingUnsavedConfigurationAlert,
            presenting: pendingConfigurationSelection
        ) { _ in
            if let nodeID = designConfigurationNodeID,
               let node = state.graph.node(withID: nodeID),
               let draft = designConfigurationDraft,
               draft.isValid(for: node, availableSSIDs: availableDesignSSIDs) {
                Button(FiliusLocalization.t("inspector.unsaved.saveAndSwitch")) {
                    saveAndApplyPendingConfigurationSelection()
                }
                .accessibilityIdentifier("design.configuration.unsaved.saveAndSwitch")
            }
            Button(FiliusLocalization.t("inspector.unsaved.discardAndSwitch"), role: .destructive) {
                discardAndApplyPendingConfigurationSelection()
            }
            .accessibilityIdentifier("design.configuration.unsaved.discardAndSwitch")
            Button(FiliusLocalization.t("inspector.unsaved.keepEditing"), role: .cancel) {
                keepEditingCurrentConfiguration()
            }
            .accessibilityIdentifier("design.configuration.unsaved.keepEditing")
        } message: { _ in
            Text(FiliusLocalization.t("inspector.unsaved.message"))
        }
        .sheet(item: documentationEditorBinding) { item in
            TopologyDocumentationItemEditorSheet(
                item: item,
                onSave: { updated in
                    send(.updateDocumentationItem(item: updated))
                    if state.lastValidationError == nil {
                        documentationEditorItemID = nil
                    }
                },
                onCancel: { documentationEditorItemID = nil }
            )
            .presentationDetents([.medium, .large])
        }
        .sheet(item: connectionPortPickerBinding) { item in
            connectionPortPicker(for: item.id)
        }
        .alert(
            FiliusLocalization.t("editor.alert.removeInterface.title"),
            isPresented: routerRemovalAlertPresented,
            presenting: pendingRouterPortRemoval
        ) { item in
            Button(FiliusLocalization.t("ui.f78b6376e028"), role: .destructive) {
                send(
                    .removeRouterInterface(
                        nodeID: item.nodeID,
                        portID: item.portID,
                        confirmed: true
                    )
                )
                pendingRouterPortRemoval = nil
            }
            Button(FiliusLocalization.t("ui.07af7cb30fca"), role: .cancel) {
                pendingRouterPortRemoval = nil
            }
        } message: { item in
            Text(FiliusLocalization.t("editor.connectionRemoved", item.label))
        }
        .alert(
            FiliusLocalization.t("project.replace.title"),
            isPresented: projectReplacementAlertPresented,
            presenting: pendingProjectReplacement
        ) { replacement in
            Button(FiliusLocalization.t(replacement.confirmKey), role: .destructive) {
                confirmPendingProjectReplacement()
            }
            .accessibilityIdentifier("project.replace.confirm")
            Button(FiliusLocalization.t("project.replace.exportFirst")) {
                pendingProjectReplacement = nil
                prepareFiliusProjectExport()
            }
            .accessibilityIdentifier("project.replace.exportFirst")
            Button(FiliusLocalization.t("project.replace.cancel"), role: .cancel) {
                pendingProjectReplacement = nil
            }
            .accessibilityIdentifier("project.replace.cancel")
        } message: { replacement in
            Text(replacement.message)
        }
    }

    func markWhatsNewSeen() {
        appPreferences.lastSeenWhatsNewRelease = FiliusWhatsNew.release
        isShowingWhatsNew = false
    }

    func completeGuidedTour() {
        // A new user just saw everything; no What's new for this release.
        appPreferences.lastSeenWhatsNewRelease = FiliusWhatsNew.release
        appPreferences.hasCompletedGuidedTour = true
        isShowingGuidedTour = false
    }

    func handleViewDisappear() {
        stopSimulationTickLoop()
        if state.simulationPhase == .running {
            send(.stopSimulation)
        }
        lanRemoteLinkController.stopAll()
    }

    var isUITesting: Bool {
        ProcessInfo.processInfo.arguments.contains("-ui-testing")
    }

    func usesCompactEditorLayout(width: CGFloat) -> Bool {
        width < 700 || (isUITesting && ProcessInfo.processInfo.arguments.contains("-compact-width-testing"))
    }

    var currentHelpContext: TopologyProductHelpContext {
        if state.simulationPhase == .running {
            return .simulation
        }
        return state.workspaceMode == .documentation ? .documentation : .design
    }

    var selectedDocumentationItem: TopologyDocumentationItem? {
        guard let id = state.selectedDocumentationItemID else { return nil }
        return state.documentationItems.first { $0.id == id }
    }

    var documentationEditorBinding: Binding<TopologyDocumentationItem?> {
        Binding(
            get: {
                guard let id = documentationEditorItemID else { return nil }
                return state.documentationItems.first { $0.id == id }
            },
            set: { item in documentationEditorItemID = item?.id }
        )
    }

    @ViewBuilder
    func editorWorkspace(width: CGFloat) -> some View {
        if state.workspaceMode == .documentation && state.simulationPhase == .stopped {
            documentationWorkspace
        } else if usesCompactEditorLayout(width: width) {
            compactEditorWorkspace
        } else {
            regularEditorWorkspace
        }
    }

    var documentationWorkspace: some View {
        HStack(spacing: 0) {
            TopologyDocumentationPaletteView(
                selectedItem: selectedDocumentationItem,
                activeTool: state.documentationTool,
                onSelectTool: { send(.setDocumentationTool(tool: $0)) },
                onEditSelected: { documentationEditorItemID = state.selectedDocumentationItemID },
                onDeleteSelected: { send(.deleteSelectedDocumentationItem) },
                onExportImage: prepareDocumentationImageExport,
                onExportPDF: prepareDocumentationPDFExport,
                modernStyle: !showsClassicChrome
            )
            .zIndex(1)
            canvasWorkspace
        }
    }

    var compactEditorWorkspace: some View {
        VStack(spacing: 0) {
            canvasWorkspace
            TopologyPaletteView(
                activeTool: state.activeTool,
                simulationPhase: state.simulationPhase,
                onSelectTool: setToolMode,
                onPaletteDragPrepared: handlePaletteDragPrepared,
                presentation: .compactShelf
            )
            .zIndex(1)
        }
    }

    var regularEditorWorkspace: some View {
        HStack(spacing: 0) {
            if !isHardwarePaletteCollapsed && regularInspectorNodeID == nil {
                TopologyPaletteView(
                    activeTool: state.activeTool,
                    simulationPhase: state.simulationPhase,
                    onSelectTool: setToolMode,
                    onPaletteDragPrepared: handlePaletteDragPrepared
                )
                .zIndex(1)
                .transition(.move(edge: .leading).combined(with: .opacity))
            }

            canvasWorkspace
                .overlay(alignment: .topLeading) {
                    if regularInspectorNodeID == nil {
                        paletteToggleButton
                    }
                }

            if let nodeID = regularInspectorNodeID {
                Divider()
                designDeviceEditor(for: nodeID, presentation: .inspector)
                    .frame(width: 360)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .onChange(of: state.selectedNodeIDs) { _, _ in
            handleRegularInspectorSelectionChange()
        }
    }

    var paletteToggleButton: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.2)) {
                isHardwarePaletteCollapsed.toggle()
            }
        } label: {
            Image(systemName: "sidebar.left")
                .frame(width: 44, height: 44)
        }
        .buttonStyle(.bordered)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 9))
        .padding(8)
        .accessibilityLabel(isHardwarePaletteCollapsed ? FiliusLocalization.t("palette.expand") : FiliusLocalization.t("palette.collapse"))
        .accessibilityIdentifier("palette.toggle")
    }

    var regularInspectorNodeID: UUID? {
        guard state.workspaceMode == .design,
              state.simulationPhase == .stopped,
              let nodeID = designConfigurationNodeID,
              let node = state.graph.node(withID: nodeID),
              node.kind != .unsupported
        else {
            return nil
        }
        return nodeID
    }

    var documentationStatusStrip: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(FiliusLocalization.t("ui.e4fecfcb0f1c"))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(showsClassicChrome ? Color.black : FiliusTheme.ink)
                Text(selectedDocumentationItem.map { FiliusLocalization.t("editor.selected", $0.kind.rawValue) }
                    ?? FiliusLocalization.t("help.documentation.create.detail"))
                    .font(.system(size: 11))
                    .foregroundStyle(showsClassicChrome ? Color.black.opacity(0.72) : FiliusTheme.secondaryText)
            }
            Spacer()
            Text(FiliusLocalization.t("editor.elementCount", state.documentationItems.count))
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(showsClassicChrome ? Color.black : FiliusTheme.ink)
                .padding(.trailing, 14)
        }
        .padding(.horizontal, 14)
        .frame(height: 76)
        .background {
            if showsClassicChrome {
                JavaConfigurationBackground()
            } else {
                FiliusTheme.panel
            }
        }
        .overlay(alignment: .top) {
            Rectangle()
                .fill(showsClassicChrome ? Color.black.opacity(0.3) : FiliusTheme.gridDot)
                .frame(height: 1)
        }
        .accessibilityIdentifier("documentation.status")
    }

    var topologyCanvas: some View {
        TopologyCanvasView(
            state: state,
            onTap: handleCanvasTap,
            onNodeDragChanged: handleNodeDragChanged,
            onNodeDragEnded: handleNodeDragEnded,
            onDocumentationSelect: { send(.selectDocumentationItem(itemID: $0)) },
            onDocumentationDragChanged: handleDocumentationDragChanged,
            onDocumentationDragEnded: handleDocumentationDragEnded,
            onDocumentationResizeChanged: handleDocumentationResizeChanged,
            onDocumentationResizeEnded: handleDocumentationResizeEnded,
            onCanvasPan: handleCanvasPan,
            onCanvasPanEnded: {
                nodeDragInFlight = false
                documentationDragInFlight = false
            },
            onMarqueeSelection: { screenRect in
                send(.selectNodes(in: state.viewport.screenRectToWorld(screenRect)))
            },
            onMagnify: handleCanvasMagnify,
            onMagnifyEnded: { },
            onConfigureNode: { requestDesignConfiguration(for: $0) },
            onDeleteNode: deleteNodeFromContextMenu,
            onStartConnection: startConnectionFromContextMenu,
            onInspectRuntimeNode: { send(.openRuntimeDevice(nodeID: $0)) },
            onDeleteLink: { send(.deleteLink(linkID: $0)) },
            nodeStyle: showsClassicChrome ? .classic : .tile,
            lens: showsClassicChrome ? nil : layerLens,
            onShowNodeHelp: { itemHelpTopic = FiliusHelpTopic(kind: $0) }
        )
        // Nodes are positioned in the panned canvas coordinate space. Clip
        // that rendering to the canvas viewport so it cannot paint over the
        // persistent toolbar, palette, or configuration strip.
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .dropDestination(for: String.self) { items, location in
            handlePaletteDrop(items: items, location: location)
        }
    }

    var canvasWorkspace: some View {
        VStack(spacing: 0) {
            topologyCanvas

            if state.workspaceMode == .documentation && state.simulationPhase == .stopped {
                documentationStatusStrip
            } else {
                javaConfigurationStrip
            }
        }
    }

    var javaConfigurationStrip: some View {
        HStack(spacing: 12) {
            Rectangle()
                .fill(Color.black.opacity(0.18))
                .frame(width: 1)

            VStack(alignment: .leading, spacing: 4) {
                Text(configurationStripTitle)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.black.opacity(0.84))

                Text(configurationStripDetail)
                    .font(.system(size: 11))
                    .foregroundStyle(Color.black.opacity(0.72))
                    .lineLimit(2)
            }

            Spacer()

            if state.simulationPhase == .stopped {
                if let selectedNode, selectedNode.kind != .unsupported {
                    Button(FiliusLocalization.t("ui.a2eb163fcbf0")) {
                        requestDesignConfiguration(for: selectedNode.id)
                    }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("design.configuration.open")

                    if selectedNode.kind == .router {
                        routerInterfaceMenu(for: selectedNode)
                    }
                }

                if !state.selectedNodeIDs.isEmpty || !state.selectedLinkIDs.isEmpty {
                    Button(FiliusLocalization.t("ui.ffa5a8a7e21d"), role: .destructive) {
                        send(.deleteSelection)
                    }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("topology.selection.delete")
                }
            }

            if state.simulationPhase == .running && appPreferences.showsVirtualClock {
                TopologyVirtualClockStatusView(
                    currentTimeMilliseconds: state.networkRuntime.state.currentTimeMilliseconds,
                    speed: appPreferences.simulationSpeed
                )
            }

            Text(FiliusLocalization.t(state.simulationPhase == .running ? "ui.16deaad00862" : "ui.41ecdc4dbc9b"))
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Color.black.opacity(0.72))
                .padding(.trailing, 14)
        }
        .frame(height: 76)
        .background {
            JavaConfigurationBackground()
        }
        .overlay(alignment: .top) {
            Rectangle()
                .fill(Color.black.opacity(0.3))
                .frame(height: 1)
        }
        .accessibilityIdentifier("java.configurationStrip")
    }

    var configurationStripTitle: String {
        if let selectedNode {
            return selectedNode.displayName
        }
        if selectedLink != nil {
            return FiliusLocalization.t("editor.config.cable")
        }
        return FiliusLocalization.t("editor.config.properties")
    }

    var configurationStripDetail: String {
        if let selectedNode {
            let occupiedPorts = selectedNode.ports.filter(\.isOccupied).count
            return FiliusLocalization.t("editor.selection.summary", javaDisplayName(for: selectedNode.kind), selectedNode.ports.count, occupiedPorts)
        }
        if let selectedLink,
           let source = state.graph.node(withID: selectedLink.sourceNodeID),
           let target = state.graph.node(withID: selectedLink.targetNodeID) {
            let sourcePort = source.ports.first(where: { $0.id == selectedLink.sourcePortID })?.label ?? "?"
            let targetPort = target.ports.first(where: { $0.id == selectedLink.targetPortID })?.label ?? "?"
            return FiliusLocalization.t("editor.selection.link", source.displayName, sourcePort, target.displayName, targetPort)
        }
        return FiliusLocalization.t("editor.selection.empty")
    }

    var selectedNode: TopologyNode? {
        guard let selectedNodeID = state.selectedNodeIDs.first else {
            return nil
        }
        return state.graph.node(withID: selectedNodeID)
    }

    var selectedLink: TopologyLink? {
        guard let linkID = state.selectedLinkIDs.first else {
            return nil
        }
        return state.graph.links.first(where: { $0.id == linkID })
    }

    @ViewBuilder
    func routerInterfaceMenu(for node: TopologyNode) -> some View {
        Menu(FiliusLocalization.t("ui.38b9db2a96c2")) {
            routerInterfaceMenuItems(for: node)
        }
        .buttonStyle(.bordered)
        .accessibilityIdentifier("router.interfaces.menu")
    }

    @ViewBuilder
    func routerInterfaceMenuItems(for node: TopologyNode) -> some View {
            Button(FiliusLocalization.t("ui.3111a40aa513")) {
                send(.addRouterInterface(nodeID: node.id, portID: UUID()))
            }
            Divider()
            ForEach(node.ports) { port in
                Button(FiliusLocalization.t("editor.port.remove", port.label), role: .destructive) {
                    if state.graph.isPortConnected(nodeID: node.id, portID: port.id) {
                        pendingRouterPortRemoval = RouterPortRemovalItem(
                            nodeID: node.id,
                            portID: port.id,
                            label: port.label
                        )
                    } else {
                        send(
                            .removeRouterInterface(
                                nodeID: node.id,
                                portID: port.id,
                                confirmed: true
                            )
                        )
                    }
                }
                .disabled(node.ports.count <= 1)
            }
    }

    func javaDisplayName(for kind: TopologyNodeKind) -> String {
        switch kind {
        case .pc:
            return FiliusLocalization.t("model.pc")
        case .notebook:
            return FiliusLocalization.t("model.notebook")
        case .networkSwitch:
            return FiliusLocalization.t("model.switch")
        case .router:
            return FiliusLocalization.t("model.router")
        case .gateway:
            return FiliusLocalization.t("model.gateway")
        case .remoteLink:
            return FiliusLocalization.t("model.remoteLink")
        case .unsupported:
            return FiliusLocalization.t("model.unsupported")
        }
    }

    var routerRemovalAlertPresented: Binding<Bool> {
        Binding(
            get: { pendingRouterPortRemoval != nil },
            set: { if !$0 { pendingRouterPortRemoval = nil } }
        )
    }

    var connectionPortPickerBinding: Binding<ConnectionPortPickerItem?> {
        Binding(
            get: {
                guard state.simulationPhase == .stopped,
                      state.activeTool == .connect,
                      let nodeID = connectionPortPickerNodeID,
                      state.graph.containsNode(id: nodeID)
                else {
                    return nil
                }
                return ConnectionPortPickerItem(id: nodeID)
            },
            set: { connectionPortPickerNodeID = $0?.id }
        )
    }

    var designDeviceSheetBinding: Binding<DesignDeviceSheetItem?> {
        Binding(
            get: {
                guard !isRegularEditorLayout,
                      state.simulationPhase == .stopped,
                      let nodeID = designConfigurationNodeID,
                      state.graph.containsNode(id: nodeID)
                else {
                    return nil
                }
                return DesignDeviceSheetItem(id: nodeID)
            },
            set: { newValue in
                if let nodeID = newValue?.id {
                    requestDesignConfiguration(for: nodeID)
                } else if !isRegularEditorLayout {
                    closeDesignConfiguration()
                }
            }
        )
    }

    var runtimeDeviceSheetBinding: Binding<RuntimeDeviceSheetItem?> {
        Binding(
            get: {
                guard let nodeID = state.openedRuntimeDeviceID,
                      state.graph.containsNode(id: nodeID),
                      !isRuntimeDeviceDocked
                else {
                    return nil
                }

                return RuntimeDeviceSheetItem(id: nodeID)
            },
            set: { newValue in
                guard let newValue else {
                    // Moving the device beside the network dismisses the cover; the device stays open.
                    if isRuntimeDeviceDocked { return }
                    send(.closeRuntimeDevice)
                    return
                }

                send(.openRuntimeDevice(nodeID: newValue.id))
            }
        )
    }

    var recoveryNoticeBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: state.lastRecoverySucceeded == false ? "exclamationmark.triangle.fill" : "arrow.clockwise.circle.fill")
                .foregroundStyle(state.lastRecoverySucceeded == false ? Color.orange : Color.green)

            Text(state.lastRecoveryMessage ?? FiliusLocalization.t("ui.66461601ca7f"))
                .font(.subheadline.weight(.semibold))
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)

            Button(FiliusLocalization.t("ui.70afe9eff3f2")) {
                send(.dismissRecoveryNotice)
            }
            .buttonStyle(.borderless)
            .accessibilityIdentifier("recovery.notice.dismiss")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color(uiColor: .secondarySystemBackground))
        )
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(state.lastRecoverySucceeded == false ? Color.orange.opacity(0.5) : Color.green.opacity(0.45), lineWidth: 1)
        }
        .accessibilityIdentifier("recovery.notice.banner")
    }


    func handleViewAppear() {
        undoCoordinator.configure(
            undoManager: systemUndoManager,
            currentState: { state },
            replaceState: { state = $0 }
        )
        configureLANRemoteLinkController()
        handleSimulationPhaseChange(state.simulationPhase)
        reconcileLANRemoteLinks()
        // UI tests (App Store screenshots) can open a sample project: -open-project <path>.
        let arguments = ProcessInfo.processInfo.arguments
        if isUITesting, let index = arguments.firstIndex(of: "-open-project"), index + 1 < arguments.count {
            let url = URL(fileURLWithPath: arguments[index + 1])
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { importFiliusProject(at: url) }
        }
        if arguments.contains("-start-tour") || (!isUITesting && !appPreferences.hasCompletedGuidedTour) {
            startTour()
        } else if !isUITesting && appPreferences.lastSeenWhatsNewRelease != FiliusWhatsNew.release {
            isShowingWhatsNew = true
        }
    }

    func handleStateReplacement(_ oldValue: UInt64, _ newValue: UInt64) {
        undoCoordinator.removeAllActions()
        filiusSupplementalArchiveEntries = [:]
        filiusOpaqueContent = .empty
        lanRemoteLinkController.stopAll()
        reconcileLANRemoteLinks()
    }

    func send(_ action: TopologyEditorAction) {
        let before = state
        var snapshot = before
        TopologyEditorReducer.reduce(state: &snapshot, action: action)
        state = snapshot
        flushLANRemoteLinkOutboundFrames()
        reconcileLANRemoteLinks()

        guard !isTourActive,
              let actionNameKey = action.undoActionNameKey,
              before.simulationPhase == .stopped,
              snapshot.simulationPhase == .stopped,
              snapshot.persistenceRevision != before.persistenceRevision
        else {
            return
        }

        undoCoordinator.record(
            before: before,
            actionName: FiliusLocalization.t(actionNameKey)
        )
    }
}

struct RuntimeDeviceSheetItem: Identifiable, Equatable {
    let id: UUID
}

struct PendingConfigurationSelection: Identifiable {
    let id = UUID()
    let nodeID: UUID?
}

struct DesignDeviceSheetItem: Identifiable, Equatable {
    let id: UUID
}

struct ConnectionPortPickerItem: Identifiable, Equatable {
    let id: UUID
}

struct RouterPortRemovalItem: Identifiable, Equatable {
    let nodeID: UUID
    let portID: UUID
    let label: String
    var id: String { "\(nodeID.uuidString)-\(portID.uuidString)" }
}
