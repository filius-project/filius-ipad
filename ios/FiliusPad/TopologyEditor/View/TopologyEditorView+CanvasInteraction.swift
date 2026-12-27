import SwiftUI
import UIKit
import UniformTypeIdentifiers

extension TopologyEditorView {
    func handleCanvasTap(_ screenPoint: CGPoint) {
        if state.workspaceMode == .documentation && state.simulationPhase == .stopped {
            let worldPoint = state.viewport.screenToWorld(screenPoint)
            guard canvasWorldBounds.contains(worldPoint) else { return }
            switch state.documentationTool {
            case .select:
                send(.selectDocumentationItem(itemID: nil))
            case .text:
                send(.createDocumentationItem(kind: .text, at: worldPoint, itemID: UUID()))
            case .rectangle:
                send(.createDocumentationItem(kind: .rectangle, at: worldPoint, itemID: UUID()))
            }
            return
        }

        let hitNodeID = state.viewport.hitTestNode(atScreenPoint: screenPoint, nodes: state.graph.nodes)

        if state.simulationPhase == .running {
            guard let hitNodeID else {
                return
            }

            send(.openRuntimeDevice(nodeID: hitNodeID))
            return
        }

        switch state.activeTool {
        case let .place(kind):
            let worldPoint = state.viewport.screenToWorld(screenPoint)
            guard canvasWorldBounds.contains(worldPoint) else {
                return
            }
            send(.setInteractionMode(mode: "canvasTap:place:\(kind.rawValue)"))
            send(.placeNode(kind: kind, at: worldPoint, nodeID: UUID()))

        case .select:
            if let hitNodeID {
                send(.selectSingleNode(nodeID: hitNodeID))
                // The glass layout has no Configure button: tapping a device opens its
                // inspector. Placing a device does not, so the canvas stays clear.
                if !showsClassicChrome, designConfigurationNodeID == nil {
                    switchDesignConfiguration(to: hitNodeID)
                }
            } else if let hitLinkID = hitTestLink(at: screenPoint) {
                send(.selectSingleLink(linkID: hitLinkID))
            } else {
                send(.clearSelection)
            }

        case .connect:
            guard let hitNodeID else {
                return
            }
            if isTourActive {
                connectFirstFreePort(of: hitNodeID)
            } else {
                connectionPortPickerNodeID = hitNodeID
            }
        }
    }

    func hitTestLink(at point: CGPoint) -> UUID? {
        let parallelCableOffsets = TopologyLink.parallelCableOffsets(for: state.graph.links)
        for link in state.graph.links.reversed()
            where linkContains(
                point: point,
                link: link,
                parallelCableOffset: parallelCableOffsets[link.id, default: 0]
            ) {
            return link.id
        }
        return nil
    }

    func linkContains(
        point: CGPoint,
        link: TopologyLink,
        parallelCableOffset: CGFloat
    ) -> Bool {
        guard let projection = state.graph.linkProjection(for: link) else {
            return false
        }
        let start = state.viewport.worldToScreen(projection.source)
        let end = state.viewport.worldToScreen(projection.target)
        let control = cableControlPoint(
            from: start,
            to: end,
            offset: parallelCableOffset
        )
        var previous = start
        for step in 1...24 {
            let t = CGFloat(step) / 24
            let inverse = 1 - t
            let startWeight = inverse * inverse
            let controlWeight = 2 * inverse * t
            let endWeight = t * t
            let sampleX = startWeight * start.x + controlWeight * control.x + endWeight * end.x
            let sampleY = startWeight * start.y + controlWeight * control.y + endWeight * end.y
            let sample = CGPoint(x: sampleX, y: sampleY)
            if distanceFrom(point, toSegmentFrom: previous, to: sample) <= 10 {
                return true
            }
            previous = sample
        }
        return false
    }

    func cableControlPoint(from start: CGPoint, to end: CGPoint, offset: CGFloat) -> CGPoint {
        let inset: CGFloat = 2
        let localWidth = abs(end.x - start.x) + (2 * inset)
        let localHeight = abs(end.y - start.y) + (2 * inset)
        let falling = (start.x - end.x) * (start.y - end.y) > 0
        let base = CGPoint(
            x: min(start.x, end.x) - inset + (localWidth / 4) * (falling ? 3 : 1),
            y: min(start.y, end.y) - inset + localHeight / 4
        )
        let length = max(hypot(end.x - start.x, end.y - start.y), 0.001)
        return CGPoint(
            x: base.x - ((end.y - start.y) / length * offset),
            y: base.y + ((end.x - start.x) / length * offset)
        )
    }

    func distanceFrom(_ point: CGPoint, toSegmentFrom start: CGPoint, to end: CGPoint) -> CGFloat {
        let dx = end.x - start.x
        let dy = end.y - start.y
        let lengthSquared = dx * dx + dy * dy
        guard lengthSquared > 0 else {
            return hypot(point.x - start.x, point.y - start.y)
        }
        let projection = max(0, min(1, ((point.x - start.x) * dx + (point.y - start.y) * dy) / lengthSquared))
        return hypot(point.x - (start.x + projection * dx), point.y - (start.y + projection * dy))
    }

    func handleNodeDragChanged(nodeID: UUID, translation: CGSize) {
        guard state.simulationPhase == .stopped,
              state.activeTool == .select,
              !isTourActive
        else {
            return
        }

        nodeDragInFlight = true

        let isStartingDrag = activeNodeDragTranslations[nodeID] == nil
        if isStartingDrag {
            undoCoordinator.beginGrouping()
            // Dragging is an individual-device operation. Collapse any link-created
            // multi-selection before applying the first movement delta.
            send(.selectSingleNode(nodeID: nodeID))
        }

        let previous = activeNodeDragTranslations[nodeID] ?? .zero
        let incrementalScreenDelta = CGSize(
            width: translation.width - previous.width,
            height: translation.height - previous.height
        )

        activeNodeDragTranslations[nodeID] = translation

        guard incrementalScreenDelta != .zero else {
            return
        }

        let worldDelta = CGSize(
            width: incrementalScreenDelta.width / max(state.viewport.scale, 0.001),
            height: incrementalScreenDelta.height / max(state.viewport.scale, 0.001)
        )

        send(.moveSelectedNodes(delta: worldDelta))
    }

    func handleNodeDragEnded(nodeID: UUID) {
        guard !isTourActive else { return }
        activeNodeDragTranslations.removeValue(forKey: nodeID)
        nodeDragInFlight = false
        undoCoordinator.endGrouping(actionName: FiliusLocalization.t("undo.action.moveNode"))
    }

    func handleDocumentationDragChanged(itemID: UUID, translation: CGSize) {
        guard state.simulationPhase == .stopped, state.workspaceMode == .documentation else { return }
        documentationDragInFlight = true
        let isStartingDrag = activeDocumentationDragTranslations[itemID] == nil
        if isStartingDrag {
            undoCoordinator.beginGrouping()
        }
        if state.selectedDocumentationItemID != itemID {
            send(.selectDocumentationItem(itemID: itemID))
        }
        let previous = activeDocumentationDragTranslations[itemID] ?? .zero
        let incrementalScreenDelta = CGSize(
            width: translation.width - previous.width,
            height: translation.height - previous.height
        )
        activeDocumentationDragTranslations[itemID] = translation
        guard incrementalScreenDelta != .zero else { return }
        let worldDelta = CGSize(
            width: incrementalScreenDelta.width / max(state.viewport.scale, 0.001),
            height: incrementalScreenDelta.height / max(state.viewport.scale, 0.001)
        )
        send(.moveSelectedDocumentationItem(delta: worldDelta))
    }

    func handleDocumentationDragEnded(itemID: UUID) {
        activeDocumentationDragTranslations.removeValue(forKey: itemID)
        documentationDragInFlight = false
        undoCoordinator.endGrouping(actionName: FiliusLocalization.t("undo.action.moveDocumentation"))
    }

    func handleDocumentationResizeChanged(
        itemID: UUID,
        handle: TopologyDocumentationResizeHandle,
        translation: CGSize
    ) {
        guard state.simulationPhase == .stopped, state.workspaceMode == .documentation,
              let item = state.documentationItems.first(where: { $0.id == itemID })
        else { return }
        if documentationResizeStartFrame?.itemID != itemID {
            undoCoordinator.beginGrouping()
            documentationResizeStartFrame = (itemID, item.frame)
        }
        guard let start = documentationResizeStartFrame?.frame else { return }
        let scale = max(state.viewport.scale, 0.001)
        let worldDelta = CGSize(width: translation.width / scale, height: translation.height / scale)
        var resized = item
        resized.frame = handle.resizedFrame(from: start, by: worldDelta)
        guard resized.frame != item.frame else { return }
        send(.updateDocumentationItem(item: resized))
    }

    func handleDocumentationResizeEnded(itemID: UUID) {
        guard documentationResizeStartFrame != nil else { return }
        documentationResizeStartFrame = nil
        undoCoordinator.endGrouping(actionName: FiliusLocalization.t("undo.action.resizeDocumentation"))
    }

    func handleCanvasPan(_ delta: CGSize) {
        // Recover if SwiftUI/XCUITest omitted a drag-ended callback after the
        // previous node or documentation gesture. Active translation state is
        // the authoritative signal that a drag is still in flight.
        if nodeDragInFlight, activeNodeDragTranslations.isEmpty {
            nodeDragInFlight = false
            undoCoordinator.endGrouping(actionName: FiliusLocalization.t("undo.action.moveNode"))
        }
        if documentationDragInFlight, activeDocumentationDragTranslations.isEmpty {
            documentationDragInFlight = false
            undoCoordinator.endGrouping(actionName: FiliusLocalization.t("undo.action.moveDocumentation"))
        }

        guard !nodeDragInFlight,
              !documentationDragInFlight,
              documentationResizeStartFrame == nil
        else {
            return
        }

        send(.panCanvas(delta: delta))
    }

    func handleCanvasMagnify(_ scaleDelta: CGFloat, anchor: CGPoint) {
        send(.zoomCanvas(scaleDelta: scaleDelta, anchor: anchor))
    }
}
