import SwiftUI
import UIKit

struct TopologyCanvasView: View {
    let state: TopologyEditorState
    let onTap: (CGPoint) -> Void
    let onNodeDragChanged: (UUID, CGSize) -> Void
    let onNodeDragEnded: (UUID) -> Void
    let onDocumentationSelect: (UUID) -> Void
    let onDocumentationDragChanged: (UUID, CGSize) -> Void
    let onDocumentationDragEnded: (UUID) -> Void
    var onDocumentationResizeChanged: (UUID, TopologyDocumentationResizeHandle, CGSize) -> Void = { _, _, _ in }
    var onDocumentationResizeEnded: (UUID) -> Void = { _ in }
    let onCanvasPan: (CGSize) -> Void
    let onCanvasPanEnded: () -> Void
    let onMarqueeSelection: (CGRect) -> Void
    let onMagnify: (CGFloat, CGPoint) -> Void
    let onMagnifyEnded: () -> Void
    let onConfigureNode: (UUID) -> Void
    let onDeleteNode: (UUID) -> Void
    let onStartConnection: (UUID) -> Void
    let onInspectRuntimeNode: (UUID) -> Void
    let onDeleteLink: (UUID) -> Void
    /// Classic draws the Java bitmaps; tile is the redesign (Figma R1).
    var nodeStyle: TopologyCanvasNodeStyle = .classic
    /// Redesign layer lens; only the tile style draws it.
    var lens: FiliusLayer?
    /// Context menu "What is this?".
    var onShowNodeHelp: (TopologyNodeKind) -> Void = { _ in }

    @State private var panTranslation: CGSize = .zero
    @State private var marqueeStart: CGPoint?
    @State private var marqueeCurrent: CGPoint?
    @State private var draggingNodeID: UUID?
    @State private var magnification: CGFloat = 1
    @ObservedObject private var cableHighlights = TopologyCableHighlightCenter.shared

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                if nodeStyle == .tile {
                    FiliusCanvasDotGrid()
                } else {
                    Color.white
                    TopologyCanvasParityBackground(simulationPhase: state.simulationPhase)
                }

                if isEditingDocumentation {
                    linkLayer
                        .accessibilityIdentifier("canvas.linkLayer")

                    cableHighlightLayer

                    nodeLayer
                        .accessibilityIdentifier("canvas.nodeLayer")

                    documentationLayer()
                } else {
                    // Design mode and generated reports put rectangles behind the
                    // topology, while text remains above those rectangles.
                    documentationLayer(showing: .rectangle)

                    if lens == .network && nodeStyle == .tile {
                        FiliusLensZonesLayer(state: state)
                    }

                    linkLayer
                        .accessibilityIdentifier("canvas.linkLayer")

                    cableHighlightLayer

                    nodeLayer
                        .accessibilityIdentifier("canvas.nodeLayer")

                    documentationLayer(showing: .text)
                }

                if let marqueeRect {
                    Rectangle()
                        .fill(Color.accentColor.opacity(0.12))
                        .overlay { Rectangle().stroke(Color.accentColor, style: StrokeStyle(lineWidth: 2, dash: [6, 4])) }
                        .frame(width: marqueeRect.width, height: marqueeRect.height)
                        .position(x: marqueeRect.midX, y: marqueeRect.midY)
                        .allowsHitTesting(false)
                        .accessibilityIdentifier("canvas.marquee")
                }
            }
            .contentShape(Rectangle())
            .overlay {
                Color.clear
                    .contentShape(Rectangle())
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityElement()
                    .accessibilityLabel(FiliusLocalization.t("canvas.accessibility"))
                    .accessibilityIdentifier("canvas.surface")
                    .allowsHitTesting(false)
            }
            .gesture(tapGesture, including: .gesture)
            .simultaneousGesture(canvasPanGesture, including: .gesture)
            .simultaneousGesture(magnificationGesture(in: proxy.size))
        }
    }

    private var marqueeRect: CGRect? {
        guard let marqueeStart, let marqueeCurrent else { return nil }
        return CGRect(
            x: min(marqueeStart.x, marqueeCurrent.x),
            y: min(marqueeStart.y, marqueeCurrent.y),
            width: abs(marqueeCurrent.x - marqueeStart.x),
            height: abs(marqueeCurrent.y - marqueeStart.y)
        )
    }

    private var usesMarqueeSelection: Bool {
        TopologyCanvasGesturePolicy.usesMarqueeSelection(for: state)
    }

    private var isEditingDocumentation: Bool {
        state.workspaceMode == .documentation && state.simulationPhase == .stopped
    }

    @ViewBuilder
    private func documentationLayer(showing kind: TopologyDocumentationItemKind? = nil) -> some View {
        TopologyDocumentationLayer(
            state: state,
            showing: kind,
            onSelect: onDocumentationSelect,
            onDragChanged: onDocumentationDragChanged,
            onDragEnded: onDocumentationDragEnded,
            onResizeChanged: onDocumentationResizeChanged,
            onResizeEnded: onDocumentationResizeEnded
        )
    }

    private var linkLayer: some View {
        let parallelCableOffsets = TopologyLink.parallelCableOffsets(for: state.graph.links)
        let positionsByNodeID = Dictionary(
            state.graph.nodes.map { ($0.id, $0.position) },
            uniquingKeysWith: { first, _ in first }
        )

        return ZStack {
            ForEach(state.graph.links) { link in
                if let source = positionsByNodeID[link.sourceNodeID],
                   let target = positionsByNodeID[link.targetNodeID] {
                    let path = javaCablePath(
                        from: source,
                        to: target,
                        controlOffset: parallelCableOffsets[link.id, default: 0]
                    )
                    path
                        .stroke(
                            state.selectedLinkIDs.contains(link.id)
                                ? Color.accentColor
                                : nodeStyle == .tile ? FiliusTheme.cable : Color(
                                    red: 64.0 / 255.0,
                                    green: 64.0 / 255.0,
                                    blue: 64.0 / 255.0
                                ),
                            style: StrokeStyle(
                                lineWidth: state.selectedLinkIDs.contains(link.id) ? 4 : 2,
                                lineCap: .butt,
                                lineJoin: .miter
                            )
                        )
                        .contentShape(path.strokedPath(StrokeStyle(lineWidth: 24, lineCap: .round)))
                        .contextMenu {
                            if state.simulationPhase == .stopped {
                                Button(FiliusLocalization.t("ui.ffa5a8a7e21d"), role: .destructive) {
                                    onDeleteLink(link.id)
                                }
                            }
                        }
                        .accessibilityIdentifier("canvas.link.\(link.id.uuidString)")
                }
            }
        }
    }

    /// Amber pulse on the cables that the frame selected in the packet view crossed.
    @ViewBuilder
    private var cableHighlightLayer: some View {
        let highlightedLinkIDs = TopologyFramePathHighlight.linkIDs(
            endpoints: cableHighlights.endpoints,
            links: state.graph.links
        )
        if !highlightedLinkIDs.isEmpty {
            let highlightedLinks = state.graph.links.filter { highlightedLinkIDs.contains($0.id) }
            let parallelCableOffsets = TopologyLink.parallelCableOffsets(for: state.graph.links)
            let positionsByNodeID = Dictionary(
                state.graph.nodes.map { ($0.id, $0.position) },
                uniquingKeysWith: { first, _ in first }
            )
            TimelineView(.animation) { context in
                let seconds = context.date.timeIntervalSinceReferenceDate
                let pulse = 0.45 + 0.55 * (sin(seconds * 2 * Double.pi * 2) + 1) / 2
                ZStack {
                    ForEach(highlightedLinks) { link in
                        if let source = positionsByNodeID[link.sourceNodeID],
                           let target = positionsByNodeID[link.targetNodeID] {
                            javaCablePath(
                                from: source,
                                to: target,
                                controlOffset: parallelCableOffsets[link.id, default: 0]
                            )
                            .stroke(
                                (nodeStyle == .tile ? FiliusTheme.simulateGreen : Color(red: 1.0, green: 0.62, blue: 0.0)).opacity(pulse),
                                style: StrokeStyle(lineWidth: 7, lineCap: .round, lineJoin: .round)
                            )
                        }
                    }
                }
            }
            .allowsHitTesting(false)
            .accessibilityElement()
            .accessibilityIdentifier("canvas.cableHighlight")
        }
    }

    private var nodeLayer: some View {
        ZStack {
            ForEach(state.graph.nodes) { node in
                nodeView(node)
            }
        }
    }

    @ViewBuilder
    private func nodeView(_ node: TopologyNode) -> some View {
        switch nodeStyle {
        case .classic: classicNodeView(node)
        case .tile: tileNodeView(node)
        }
    }

    private func classicNodeView(_ node: TopologyNode) -> some View {
        let isSelected = state.selectedNodeIDs.contains(node.id)
        let screenPosition = state.viewport.worldToScreen(node.position)
        let iconSize = javaIconSize(for: node.kind)
        let javaLabelHeight: CGFloat = 15

        return VStack(spacing: 0) {
            TopologyCanvasNodeIcon(
                kind: node.kind,
                remoteLinkStatus: state.remoteLinkVisualState(for: node.id)
            )
            .frame(width: iconSize.width, height: iconSize.height)

            Text(state.displayLabel(for: node))
                .font(.system(size: 11))
                .foregroundStyle(Color.black)
                .lineLimit(1)
                .frame(height: javaLabelHeight)
                .padding(.horizontal, 2)
        }
        .padding(3)
        .background(
            isSelected ? FiliusExperienceTokens.selectedSurface : Color.clear,
            in: RoundedRectangle(cornerRadius: 9, style: .continuous)
        )
        .overlay {
            if isSelected {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .stroke(Color.accentColor, lineWidth: 2)
            }
        }
        // Java stores the hardware image center as the cable endpoint and lays
        // the caption below it. Offset the complete SwiftUI label so the image,
        // rather than the image-plus-caption stack, remains centered on the node.
        .position(x: screenPosition.x, y: screenPosition.y + (javaLabelHeight / 2))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(FiliusLocalization.t("canvas.node", state.displayLabel(for: node), accessibilityNodeLabel(for: node.kind)))
        .accessibilityHint(state.simulationPhase == .running ? FiliusLocalization.t("ui.a8000a8ff0b8") : FiliusLocalization.t("ui.7b0cc03c8d1d"))
        .accessibilityValue(state.remoteLinkVisualState(for: node.id)?.localizedDescription ?? "")
        .accessibilityAddTraits(state.simulationPhase == .running ? .isButton : [])
        .accessibilityIdentifier("canvas.node.\(node.id.uuidString)")
        .contextMenu {
            if state.simulationPhase == .stopped {
                if node.kind != .unsupported {
                    Button(FiliusLocalization.t("ui.a2eb163fcbf0")) { onConfigureNode(node.id) }
                }
                Button(FiliusLocalization.t("context.connect")) { onStartConnection(node.id) }
                Button(FiliusLocalization.t("ui.ffa5a8a7e21d"), role: .destructive) { onDeleteNode(node.id) }
            } else if node.kind.isPCClassEndpoint {
                Button(FiliusLocalization.t("context.inspectRuntime")) { onInspectRuntimeNode(node.id) }
            }
            nodeHelpButton(node.kind)
        }
        .highPriorityGesture(
            DragGesture(minimumDistance: 6)
                .onChanged { drag in
                    draggingNodeID = node.id
                    marqueeStart = nil
                    marqueeCurrent = nil
                    onNodeDragChanged(node.id, drag.translation)
                }
                .onEnded { _ in
                    onNodeDragEnded(node.id)
                    Task { @MainActor in
                        await Task.yield()
                        draggingNodeID = nil
                    }
                }
        )
    }

    @ViewBuilder
    private func nodeHelpButton(_ kind: TopologyNodeKind) -> some View {
        if kind != .unsupported {
            Button(FiliusLocalization.t("help.whatIsThis"), systemImage: "questionmark.circle") { onShowNodeHelp(kind) }
        }
    }

    private func tileNodeView(_ node: TopologyNode) -> some View {
        let isSelected = state.selectedNodeIDs.contains(node.id)
        let screenPosition = state.viewport.worldToScreen(node.position)
        let highestLayer = FiliusLayer.highest(for: node.kind)
        // Devices that do not work on the chosen lens layer turn grey.
        let isBelowLens = lens.map { highestLayer.rawValue < $0.rawValue } ?? false
        let layerColor = isBelowLens ? FiliusTheme.disabledText : highestLayer.color
        let ipAddress = state.runtimeDeviceConfigurations[node.id]?.ipAddress ?? ""
        let labelBlockHeight: CGFloat = 21

        return VStack(spacing: 4) {
            Group {
                // Every device, Remote Link included, uses the 2.0 symbol; the Java artwork is for Classic only.
                Image(systemName: TopologyCanvasNodeStyle.symbol(for: node.kind))
                    .font(.system(size: 24, weight: .medium))
                    .foregroundStyle(isBelowLens ? FiliusTheme.disabledText : FiliusTheme.ink)
            }
            .frame(width: 60, height: 60)
            .background(FiliusTheme.panel, in: RoundedRectangle(cornerRadius: FiliusTheme.Radius.node, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: FiliusTheme.Radius.node, style: .continuous)
                    .stroke(isSelected ? FiliusTheme.brandRed : layerColor, lineWidth: isSelected ? 3 : 2)
            }
            .shadow(color: FiliusTheme.shadow.opacity(0.1), radius: 7, y: 4)
            .overlay(alignment: .bottomTrailing) {
                if node.kind == .remoteLink, let status = state.remoteLinkVisualState(for: node.id) {
                    RemoteLinkStatusBadge(status: status).offset(x: 6, y: 6)
                }
            }
            .overlay(alignment: .topTrailing) {
                if lens != nil {
                    FiliusLayerBadge(layer: highestLayer).offset(x: 10, y: -8)
                }
            }

            Text(state.displayLabel(for: node))
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(FiliusTheme.ink)
                .lineLimit(1)
                .frame(height: 17)
        }
        .overlay(alignment: .top) {
            if let lens {
                VStack(spacing: 1) {
                    ForEach(state.lensLines(for: node, lens: lens), id: \.self) { line in
                        Text(line)
                    }
                }
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(lens.color)
                .lineLimit(1)
                .fixedSize()
                .offset(y: 83)
            }
        }
        // The tile centre is the cable endpoint, like the Java image centre.
        .position(x: screenPosition.x, y: screenPosition.y + (labelBlockHeight / 2))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(FiliusLocalization.t("canvas.node", state.displayLabel(for: node), accessibilityNodeLabel(for: node.kind)))
        .accessibilityHint(state.simulationPhase == .running ? FiliusLocalization.t("ui.a8000a8ff0b8") : FiliusLocalization.t("ui.7b0cc03c8d1d"))
        .accessibilityValue(state.remoteLinkVisualState(for: node.id)?.localizedDescription ?? "")
        .accessibilityAddTraits(state.simulationPhase == .running ? .isButton : [])
        .accessibilityIdentifier("canvas.node.\(node.id.uuidString)")
        .contextMenu {
            if state.simulationPhase == .stopped {
                if node.kind != .unsupported {
                    Button(FiliusLocalization.t("ui.a2eb163fcbf0"), systemImage: "slider.horizontal.3") { onConfigureNode(node.id) }
                }
                Button(FiliusLocalization.t("context.connect"), systemImage: FiliusSymbol.cable.rawValue) { onStartConnection(node.id) }
            } else if node.kind.isPCClassEndpoint {
                Button(FiliusLocalization.t("context.inspectRuntime"), systemImage: "macwindow") { onInspectRuntimeNode(node.id) }
            }
            if !ipAddress.isEmpty, ipAddress != "0.0.0.0" {
                Button(FiliusLocalization.t("context.copyIPAddress"), systemImage: "doc.on.doc") {
                    UIPasteboard.general.string = ipAddress
                }
            }
            nodeHelpButton(node.kind)
            if state.simulationPhase == .stopped {
                Divider()
                Button(FiliusLocalization.t("ui.ffa5a8a7e21d"), systemImage: "trash", role: .destructive) { onDeleteNode(node.id) }
            }
        }
        .highPriorityGesture(
            DragGesture(minimumDistance: 6)
                .onChanged { drag in
                    draggingNodeID = node.id
                    marqueeStart = nil
                    marqueeCurrent = nil
                    onNodeDragChanged(node.id, drag.translation)
                }
                .onEnded { _ in
                    onNodeDragEnded(node.id)
                    Task { @MainActor in
                        await Task.yield()
                        draggingNodeID = nil
                    }
                }
        )
    }

    private func javaCablePath(from source: CGPoint, to target: CGPoint, controlOffset: CGFloat) -> Path {
        let start = state.viewport.worldToScreen(source)
        let end = state.viewport.worldToScreen(target)
        // JCablePanel first creates a two-point bounding panel with a two-pixel
        // stroke inset. Its photo-icon curve uses the upper quarter for Y and
        // the right three-quarter X for falling lines; rising lines use the
        // left quarter. Reproducing that local-coordinate calculation gives the
        // same characteristic Java cable bow instead of a generic 25% curve.
        let inset: CGFloat = 2
        let localWidth = abs(end.x - start.x) + (2 * inset)
        let localHeight = abs(end.y - start.y) + (2 * inset)
        let hasFallingJavaSlope = (start.x - end.x) * (start.y - end.y) > 0
        let localControlX = (localWidth / 4) * (hasFallingJavaSlope ? 3 : 1)
        let localControlY = localHeight / 4
        let baseControl = CGPoint(
            x: min(start.x, end.x) - inset + localControlX,
            y: min(start.y, end.y) - inset + localControlY
        )
        let length = max(hypot(end.x - start.x, end.y - start.y), 0.001)
        let control = CGPoint(
            x: baseControl.x - ((end.y - start.y) / length * controlOffset),
            y: baseControl.y + ((end.x - start.x) / length * controlOffset)
        )

        return Path { path in
            path.move(to: start)
            path.addQuadCurve(to: end, control: control)
        }
    }

    private func javaIconSize(for kind: TopologyNodeKind) -> CGSize {
        switch kind {
        case .pc:
            return CGSize(width: 64, height: 94)
        case .notebook:
            return CGSize(width: 84, height: 80)
        case .networkSwitch, .unsupported:
            return CGSize(width: 70, height: 52)
        case .router, .gateway:
            return CGSize(width: 77, height: 58)
        case .remoteLink:
            return CGSize(width: 80, height: 56)
        }
    }

    private var tapGesture: some Gesture {
        SpatialTapGesture()
            .onEnded { value in
                onTap(value.location)
            }
    }

    private var canvasPanGesture: some Gesture {
        DragGesture(minimumDistance: 8)
            .onChanged { value in
                if draggingNodeID != nil {
                    marqueeStart = nil
                    marqueeCurrent = nil
                    return
                }
                if state.viewport.hitTestNode(
                    atScreenPoint: value.startLocation,
                    nodes: state.graph.nodes
                ) != nil {
                    if usesMarqueeSelection { onTap(value.startLocation) }
                    return
                }

                if usesMarqueeSelection {
                    if marqueeStart == nil { marqueeStart = value.startLocation }
                    marqueeCurrent = value.location
                    return
                }

                let delta = CGSize(
                    width: value.translation.width - panTranslation.width,
                    height: value.translation.height - panTranslation.height
                )
                panTranslation = value.translation
                onCanvasPan(delta)
            }
            .onEnded { _ in
                if draggingNodeID != nil {
                    marqueeStart = nil
                    marqueeCurrent = nil
                    panTranslation = .zero
                    onCanvasPanEnded()
                    return
                }
                if usesMarqueeSelection, let marqueeRect, marqueeRect.width >= 8, marqueeRect.height >= 8 {
                    onMarqueeSelection(marqueeRect)
                }
                marqueeStart = nil
                marqueeCurrent = nil
                panTranslation = .zero
                onCanvasPanEnded()
            }
    }

    private func magnificationGesture(in canvasSize: CGSize) -> some Gesture {
        MagnifyGesture()
            .onChanged { value in
                let delta = value.magnification / magnification
                magnification = value.magnification
                onMagnify(
                    delta,
                    TopologyCanvasGesturePolicy.magnificationAnchor(
                        normalizedAnchor: CGPoint(x: value.startAnchor.x, y: value.startAnchor.y),
                        canvasSize: canvasSize
                    )
                )
            }
            .onEnded { _ in
                magnification = 1
                onMagnifyEnded()
            }
    }

    private func accessibilityNodeLabel(for kind: TopologyNodeKind) -> String {
        switch kind {
        case .pc:
            // M008/S03 approved Java parity anchor retained; the spoken value is localized: return "PC node"
            return FiliusLocalization.t("accessibility.node.pc")
        case .notebook:
            // M008/S03 approved Java parity anchor retained; the spoken value is localized: return "Notebook node"
            return FiliusLocalization.t("accessibility.node.notebook")
        case .networkSwitch:
            // M008/S03 approved Java parity anchor retained; the spoken value is localized: return "Switch node"
            return FiliusLocalization.t("accessibility.node.switch")
        case .router:
            // M008/S03 approved Java parity anchor retained; the spoken value is localized: return "Router node"
            return FiliusLocalization.t("accessibility.node.router")
        case .gateway:
            // M008/S03 approved Java parity anchor retained; the spoken value is localized: return "Gateway node"
            return FiliusLocalization.t("accessibility.node.gateway")
        case .remoteLink:
            // M008/S04 approved Java parity anchor retained; the spoken value is localized: return "Remote Link node"
            return FiliusLocalization.t("accessibility.node.remoteLink")
        case .unsupported:
            // M008/S03 approved Java parity anchor retained; the spoken value is localized: return "Unsupported node"
            return FiliusLocalization.t("accessibility.node.unsupported")
        }
    }
}

struct TopologyCanvasGesturePolicy {
    static func usesMarqueeSelection(for state: TopologyEditorState) -> Bool {
        let hasSelection = !state.selectedNodeIDs.isEmpty
            || !state.selectedLinkIDs.isEmpty
            || state.selectedDocumentationItemID != nil

        return state.simulationPhase == .stopped
            && state.workspaceMode == .design
            && state.activeTool == .select
            && hasSelection
    }

    static func magnificationAnchor(normalizedAnchor: CGPoint, canvasSize: CGSize) -> CGPoint {
        guard normalizedAnchor.x.isFinite, normalizedAnchor.y.isFinite,
              canvasSize.width.isFinite, canvasSize.height.isFinite,
              canvasSize.width > 0, canvasSize.height > 0
        else {
            let fallbackWidth = canvasSize.width.isFinite ? max(canvasSize.width, 0) : 0
            let fallbackHeight = canvasSize.height.isFinite ? max(canvasSize.height, 0) : 0
            return CGPoint(x: fallbackWidth / 2, y: fallbackHeight / 2)
        }

        return CGPoint(
            x: normalizedAnchor.x * canvasSize.width,
            y: normalizedAnchor.y * canvasSize.height
        )
    }
}

private struct TopologyCanvasParityBackground: View {
    let simulationPhase: TopologySimulationPhase

    var body: some View {
        let relativePath = simulationPhase == .running
            ? "allgemein/simulationshg.png"
            : "allgemein/entwurfshg.png"

        if let image = TopologyParityAssetLoader.load(relativePath: relativePath) {
            Image(uiImage: image)
                .resizable(resizingMode: .tile)
        } else {
            Color.white
        }
    }
}

private struct TopologyCanvasNodeIcon: View {
    let kind: TopologyNodeKind
    let remoteLinkStatus: RemoteLinkVisualState?

    @ViewBuilder
    var body: some View {
        if kind == .remoteLink {
            RemoteLinkSymbolView(status: remoteLinkStatus)
        } else if let image = TopologyParityAssetLoader.load(relativePath: iconRelativePath(for: kind)) {
            Image(uiImage: image)
                .resizable()
                .aspectRatio(contentMode: .fit)
        } else {
            Image(systemName: fallbackSystemImage(for: kind))
                .resizable()
                .aspectRatio(contentMode: .fit)
                .padding(12)
                .foregroundStyle(Color.black)
        }
    }

    private func iconRelativePath(for kind: TopologyNodeKind) -> String {
        switch kind {
        case .pc:
            return "hardware/server.png"
        case .notebook:
            return "hardware/laptop.png"
        case .networkSwitch:
            return "hardware/switch.png"
        case .router:
            return "hardware/router.png"
        case .gateway:
            return "hardware/gateway.png"
        case .remoteLink:
            return ""
        case .unsupported:
            return "hardware/cloud.png"
        }
    }

    private func fallbackSystemImage(for kind: TopologyNodeKind) -> String {
        switch kind {
        case .pc:
            return "desktopcomputer"
        case .notebook:
            return "laptopcomputer"
        case .networkSwitch:
            return "switch.2"
        case .router:
            return "arrow.triangle.branch"
        case .gateway:
            return "network"
        case .remoteLink:
            return "point.3.connected.trianglepath.dotted"
        case .unsupported:
            return "questionmark.circle"
        }
    }
}

enum TopologyCanvasNodeStyle: Equatable {
    case classic
    case tile

    static func symbol(for kind: TopologyNodeKind) -> String {
        switch kind {
        case .pc: "desktopcomputer"
        case .notebook: "laptopcomputer"
        case .networkSwitch: "rectangle.connected.to.line.below"
        case .router: "wifi.router"
        case .gateway: "globe"
        case .remoteLink: "point.3.connected.trianglepath.dotted"
        case .unsupported: "questionmark.circle"
        }
    }
}

/// Redesign canvas: a dot grid in theme colours, so it follows dark mode.
private struct FiliusCanvasDotGrid: View {
    var body: some View {
        Canvas { context, size in
            let spacing: CGFloat = 20
            var y: CGFloat = spacing / 2
            while y < size.height {
                var x: CGFloat = spacing / 2
                while x < size.width {
                    context.fill(Path(ellipseIn: CGRect(x: x - 1, y: y - 1, width: 2, height: 2)), with: .color(FiliusTheme.gridDot))
                    x += spacing
                }
                y += spacing
            }
        }
        .background(FiliusTheme.canvasBackground)
        .accessibilityHidden(true)
    }
}
