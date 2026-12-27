import SwiftUI
import UIKit
import UniformTypeIdentifiers

extension TopologyEditorView {
    func setToolMode(_ mode: TopologyEditorToolMode) {
        send(.setActiveTool(mode: mode))

        switch mode {
        case .select:
            send(.setInteractionMode(mode: "paletteTap:select"))
        case .connect:
            send(.setInteractionMode(mode: "paletteTap:connect"))
        case let .place(kind):
            send(.setInteractionMode(mode: "paletteTap:place:\(kind.rawValue)"))
        }
    }

    func handleNewProject() {
        undoCoordinator.removeAllActions()
        stopSimulationTickLoop()
        filiusSupplementalArchiveEntries = [:]
        filiusOpaqueContent = .empty

        var replacementState = TopologyEditorState()
        replacementState.persistenceRevision = 1
        replacementState.lastPersistedRevision = 0
        onExternalStateReplacement(replacementState)
    }

    func handleFiliusProjectImport(_ result: Result<[URL], Error>) {
        if isTourActive {
            // A file opened from outside: bring the user's project back first, so the
            // replace question is about that project and not the practice one.
            endTour()
            DispatchQueue.main.async { handleFiliusProjectImport(result) }
            return
        }
        let url: URL
        do {
            guard let selectedURL = try result.get().first else {
                return
            }
            url = selectedURL
        } catch {
            guard !isUserCancellation(error) else { return }
            projectFileNotice = ProjectFileNotice(
                title: FiliusLocalization.t("project.openFailed.title"),
                message: projectFileErrorMessage(error)
            )
            return
        }
        if currentProjectHasContent {
            pendingProjectReplacement = .open(url)
        } else {
            importFiliusProject(at: url)
        }
    }

    func requestNewProject() {
        if currentProjectHasContent {
            pendingProjectReplacement = .new
        } else {
            handleNewProject()
        }
    }

    var currentProjectHasContent: Bool {
        !state.graph.nodes.isEmpty || !state.documentationItems.isEmpty
    }

    func confirmPendingProjectReplacement() {
        guard let replacement = pendingProjectReplacement else { return }
        pendingProjectReplacement = nil
        switch replacement {
        case let .open(url):
            importFiliusProject(at: url)
        case .new:
            handleNewProject()
        }
    }

    var projectReplacementAlertPresented: Binding<Bool> {
        Binding(
            get: { pendingProjectReplacement != nil },
            set: { if !$0 { pendingProjectReplacement = nil } }
        )
    }

    func importFiliusProject(at url: URL) {
        do {
            let accessedSecurityScope = url.startAccessingSecurityScopedResource()
            defer {
                if accessedSecurityScope {
                    url.stopAccessingSecurityScopedResource()
                }
            }

            guard FiliusProjectImportResourcePolicy.accepts(fileURL: url) else {
                throw ProjectFileOperationError(FiliusLocalization.t("project.import.unsupportedFileType"))
            }

            let resourceValues = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
            guard FiliusProjectImportResourcePolicy.accepts(isRegularFile: resourceValues.isRegularFile) else {
                throw ProjectFileOperationError(FiliusLocalization.t("project.import.notRegularFile"))
            }
            if let fileSize = resourceValues.fileSize, fileSize > 256 * 1_024 * 1_024 {
                throw ProjectFileOperationError(FiliusLocalization.t("project.import.tooLarge"))
            }

            let archiveData = try Data(contentsOf: url, options: .mappedIfSafe)
            let importedArchive = try TopologyProjectStore.importFiliusArchiveDocument(archiveData)
            let imported = importedArchive.project
            var importedState = imported.state
            let nextRevision = state.persistenceRevision == UInt64.max
                ? UInt64(1)
                : state.persistenceRevision + 1
            importedState.persistenceRevision = max(importedState.persistenceRevision, nextRevision)
            importedState.lastPersistedRevision = importedState.persistenceRevision > 0
                ? importedState.persistenceRevision - 1
                : 0
            if !showsClassicChrome {
                // The glass toolbar and device palette float over the canvas;
                // Java-made projects often start at the top-left corner, under them.
                importedState.viewport = importedState.viewport.keeping(
                    importedState.graph.nodes.map(\.position),
                    atOrBeyond: CGPoint(x: 180, y: 160)
                )
            }
            filiusSupplementalArchiveEntries = [:]
            filiusOpaqueContent = .empty
            onExternalStateReplacement(importedState)
            filiusSupplementalArchiveEntries = importedArchive.supplementalEntries
            filiusOpaqueContent = importedArchive.opaqueContent

            var details = FiliusLocalization.t("project.import.summary", imported.report.importedNodeCount, imported.report.importedLinkCount, imported.report.importedDocumentationItemCount, url.lastPathComponent)
            details += " " + FiliusLocalization.t("project.import.archiveSummary", importedArchive.archiveEntryPaths.count, importedArchive.supplementalEntries.count)
            if imported.report.skippedNodeCount > 0 {
                details += " " + FiliusLocalization.t("project.import.skippedDevices", imported.report.skippedNodeCount)
            }
            if !imported.report.warnings.isEmpty {
                details += "\n\n" + FiliusLocalization.t("project.compatibilityNotices") + ":\n- " + imported.report.warnings.joined(separator: "\n- ")
            }
            projectFileNotice = ProjectFileNotice(title: FiliusLocalization.t("project.opened.title"), message: details)
        } catch {
            guard !isUserCancellation(error) else { return }
            projectFileNotice = ProjectFileNotice(
                title: FiliusLocalization.t("project.openFailed.title"),
                message: projectFileErrorMessage(error)
            )
        }
    }

    func prepareFiliusProjectExport() {
        do {
            let export = try TopologyProjectStore.exportFiliusArchiveWithReport(
                from: state,
                supplementalEntries: filiusSupplementalArchiveEntries,
                opaqueContent: filiusOpaqueContent
            )
            let temporaryURL = FileManager.default.temporaryDirectory
                .appendingPathComponent(FiliusLocalization.t("project.filename.fls"))
            try? FileManager.default.removeItem(at: temporaryURL)
            try export.data.write(to: temporaryURL, options: .atomic)
            // Couple the prepared URL and its presentation into one item. This
            // prevents SwiftUI from presenting a sheet before the export payload is
            // available, which previously left Save showing an empty loading sheet.
            filiusExportSession = FiliusProjectExportSession(
                fileURL: temporaryURL,
                report: export.report
            )
        } catch {
            projectFileNotice = ProjectFileNotice(
                title: FiliusLocalization.t("project.saveFailed.title"),
                message: projectFileErrorMessage(error)
            )
        }
    }

    func handleFiliusProjectExport(
        _ result: Result<URL, Error>,
        session: FiliusProjectExportSession
    ) {
        defer {
            cleanupFiliusProjectExport(at: session.fileURL)
            if filiusExportSession?.id == session.id {
                filiusExportSession = nil
            }
        }
        switch result {
        case let .success(url):
            // M007/S03 approved autosave-separation anchor retained: Native autosave remains active separately.
            var details = FiliusLocalization.t("project.export.summary", url.lastPathComponent)
            if !session.report.warnings.isEmpty {
                details += "\n\n" + FiliusLocalization.t("project.compatibilityNotices") + ":\n- " + session.report.warnings.joined(separator: "\n- ")
            }
            projectFileNotice = ProjectFileNotice(
                title: FiliusLocalization.t("project.saved.title"),
                message: details
            )
        case let .failure(error):
            guard !isUserCancellation(error) else { return }
            projectFileNotice = ProjectFileNotice(
                title: FiliusLocalization.t("project.saveFailed.title"),
                message: projectFileErrorMessage(error)
            )
        }
    }

    func cleanupFiliusProjectExport(at fileURL: URL) {
        try? FileManager.default.removeItem(at: fileURL)
    }

    func prepareDocumentationImageExport() {
        guard let data = TopologyDocumentationReportRenderer.makePNGData(state: state) else {
            projectFileNotice = ProjectFileNotice(
                title: FiliusLocalization.t("documentation.image.exportFailed.title"),
                message: FiliusLocalization.t("documentation.image.rendererFailed")
            )
            return
        }
        documentationImageDocument = TopologyPNGFileDocument(data: data)
        isExportingDocumentationImage = true
    }

    func handleDocumentationImageExport(_ result: Result<URL, Error>) {
        defer { documentationImageDocument = nil }
        switch result {
        case let .success(url):
            projectFileNotice = ProjectFileNotice(
                title: FiliusLocalization.t("documentation.image.saved.title"),
                message: FiliusLocalization.t("documentation.image.saved.message", url.lastPathComponent, 1024, 768)
            )
        case let .failure(error):
            guard !isUserCancellation(error) else { return }
            projectFileNotice = ProjectFileNotice(
                title: FiliusLocalization.t("documentation.image.saveFailed.title"),
                message: error.localizedDescription
            )
        }
    }

    func prepareDocumentationPDFExport() {
        let data = TopologyDocumentationReportRenderer.makePDFData(state: state)
        documentationPDFDocument = TopologyPDFFileDocument(data: data)
        isExportingDocumentationPDF = true
    }

    func handleDocumentationPDFExport(_ result: Result<URL, Error>) {
        defer { documentationPDFDocument = nil }
        switch result {
        case let .success(url):
            let report = TopologyDocumentationReport(state: state)
            projectFileNotice = ProjectFileNotice(
                title: FiliusLocalization.t("report.saved.title"),
                message: FiliusLocalization.t("report.saved.message", url.lastPathComponent, report.nodeCount, report.linkCount, report.textAnnotationCount, report.rectangleCount)
            )
        case let .failure(error):
            guard !isUserCancellation(error) else { return }
            projectFileNotice = ProjectFileNotice(
                title: FiliusLocalization.t("report.saveFailed"),
                message: error.localizedDescription
            )
        }
    }

    func prepareDetailedReportExport() {
        detailedReportDocument = TopologyTextFileDocument(
            text: TopologyDetailedReportTextRenderer.render(
                state: state,
                context: TopologyDetailedReportContext(
                    packetLossPolicyDescription: state.networkRuntime.state.globalPacketLossEnabled
                        ? "drop all frames"
                        : "disabled"
                )
            )
        )
        isExportingDetailedReport = true
    }

    func handleDetailedReportExport(_ result: Result<URL, Error>) {
        defer { detailedReportDocument = nil }
        handleTextExport(
            result,
            successTitle: FiliusLocalization.t("report.detailed.saved.title"),
            failureTitle: FiliusLocalization.t("report.detailed.failed.title")
        )
    }

    func preparePacketCaptureExport(nodeID: UUID, interfaceID: UUID?) {
        packetCaptureDocument = TopologyTextFileDocument(
            text: TopologyPacketCaptureTextExportFormatter.renderTSV(
                state: state,
                scope: TopologyPacketCaptureExportScope(
                    nodeID: nodeID,
                    interfaceID: interfaceID
                )
            )
        )
        isExportingPacketCapture = true
    }

    func handlePacketCaptureExport(_ result: Result<URL, Error>) {
        defer { packetCaptureDocument = nil }
        handleTextExport(
            result,
            successTitle: FiliusLocalization.t("packet.export.saved.title"),
            failureTitle: FiliusLocalization.t("packet.export.failed.title")
        )
    }

    func handleTextExport(
        _ result: Result<URL, Error>,
        successTitle: String,
        failureTitle: String
    ) {
        switch result {
        case .success(let url):
            projectFileNotice = ProjectFileNotice(
                title: successTitle,
                message: FiliusLocalization.t("text.export.saved.message", url.lastPathComponent)
            )
        case .failure(let error):
            guard !isUserCancellation(error) else { return }
            projectFileNotice = ProjectFileNotice(title: failureTitle, message: error.localizedDescription)
        }
    }

    func isUserCancellation(_ error: Error) -> Bool {
        (error as NSError).code == NSUserCancelledError
    }

    func projectFileErrorMessage(_ error: Error) -> String {
        if let archiveError = error as? TopologyFLSArchiveError {
            return FiliusLocalization.t("persistence.code", archiveError.code.rawValue, archiveError.localizedDescription)
        }
        if let compatibilityError = error as? TopologyFLSCompatibilityError {
            return FiliusLocalization.t("persistence.code", compatibilityError.code.rawValue, compatibilityError.detail)
        }
        return error.localizedDescription
    }
}
