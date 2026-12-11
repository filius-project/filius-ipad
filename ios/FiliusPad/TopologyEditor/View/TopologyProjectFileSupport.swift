import SwiftUI
import UIKit
import UniformTypeIdentifiers

enum PendingProjectReplacement {
    case open(URL)
    case new

    var confirmKey: String {
        switch self {
        case .open: return "project.replace.confirmOpen"
        case .new: return "project.replace.confirmNew"
        }
    }

    var message: String {
        switch self {
        case let .open(url):
            return FiliusLocalization.t("project.replace.openMessage", url.lastPathComponent)
        case .new:
            return FiliusLocalization.t("project.replace.newMessage")
        }
    }
}

struct ProjectFileNotice: Identifiable {
    let id = UUID()
    let title: String
    let message: String
}

struct ProjectFileOperationError: LocalizedError {
    let message: String

    init(_ message: String) {
        self.message = message
    }

    var errorDescription: String? { message }
}

struct FiliusProjectExportSession: Identifiable {
    let id = UUID()
    let fileURL: URL
    let report: TopologyFLSExportReport
}

struct FiliusProjectExportPicker: UIViewControllerRepresentable {
    let fileURL: URL
    let onCompletion: (Result<URL, Error>) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onCompletion: onCompletion)
    }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forExporting: [fileURL], asCopy: true)
        picker.delegate = context.coordinator
        picker.shouldShowFileExtensions = true
        picker.view.accessibilityIdentifier = "project.export.picker"
        return picker
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) { }

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onCompletion: (Result<URL, Error>) -> Void
        private var hasCompleted = false

        init(onCompletion: @escaping (Result<URL, Error>) -> Void) {
            self.onCompletion = onCompletion
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            guard let url = urls.first else {
                finish(.failure(CancellationError()))
                return
            }
            finish(.success(url))
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            finish(.failure(CancellationError()))
        }

        private func finish(_ result: Result<URL, Error>) {
            guard !hasCompleted else { return }
            hasCompleted = true
            onCompletion(result)
        }
    }
}

struct FiliusProjectFileDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.filiusProjectArchive] }
    static var writableContentTypes: [UTType] { [.filiusProjectArchive] }

    let archiveData: Data

    init(archiveData: Data) {
        self.archiveData = archiveData
    }

    init(configuration: ReadConfiguration) throws {
        guard let archiveData = configuration.file.regularFileContents else {
            throw ProjectFileOperationError(FiliusLocalization.t("project.import.unreadableData"))
        }
        self.archiveData = archiveData
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: archiveData)
    }
}

enum FiliusProjectImportResourcePolicy {
    static let allowedContentTypes: [UTType] = [.filiusProjectArchive, .data]

    static func accepts(fileURL: URL) -> Bool {
        fileURL.pathExtension.caseInsensitiveCompare("fls") == .orderedSame
    }

    static func accepts(isRegularFile: Bool?) -> Bool {
        isRegularFile == true
    }
}

extension UTType {
    static let filiusProjectArchive = UTType(
        exportedAs: "com.filius.pad.fls",
        conformingTo: .zip
    )
}
struct TopologyEditorPersistencePresentationModifier: ViewModifier {
    @Binding var isImportingProject: Bool
    @Binding var exportSession: FiliusProjectExportSession?
    let onImport: (Result<[URL], Error>) -> Void
    let onExport: (Result<URL, Error>, FiliusProjectExportSession) -> Void
    let onCleanupExport: (URL) -> Void

    func body(content: Content) -> some View {
        content
            .fileImporter(
                isPresented: $isImportingProject,
                allowedContentTypes: FiliusProjectImportResourcePolicy.allowedContentTypes,
                allowsMultipleSelection: false,
                onCompletion: onImport
            )
            .sheet(item: $exportSession) { session in
                FiliusProjectExportPicker(
                    fileURL: session.fileURL,
                    onCompletion: { result in onExport(result, session) }
                )
                .onDisappear {
                    onCleanupExport(session.fileURL)
                    if exportSession?.id == session.id {
                        exportSession = nil
                    }
                }
            }
            .onOpenURL { url in
                guard url.isFileURL else { return }
                onImport(.success([url]))
            }
    }
}

struct TopologyEditorTextExportPresentationModifier: ViewModifier {
    @Binding var isExportingDocumentationImage: Bool
    let documentationImageDocument: TopologyPNGFileDocument?
    let onDocumentationImageExport: (Result<URL, Error>) -> Void
    @Binding var isExportingDocumentationPDF: Bool
    let documentationPDFDocument: TopologyPDFFileDocument?
    let onDocumentationPDFExport: (Result<URL, Error>) -> Void
    @Binding var isExportingDetailedReport: Bool
    let detailedReportDocument: TopologyTextFileDocument?
    let onDetailedReportExport: (Result<URL, Error>) -> Void
    @Binding var isExportingPacketCapture: Bool
    let packetCaptureDocument: TopologyTextFileDocument?
    let onPacketCaptureExport: (Result<URL, Error>) -> Void
    @Binding var notice: ProjectFileNotice?

    func body(content: Content) -> some View {
        content
            .fileExporter(
                isPresented: $isExportingDocumentationImage,
                document: documentationImageDocument,
                contentType: .png,
                defaultFilename: FiliusLocalization.t("project.filename.documentationPNG"),
                onCompletion: onDocumentationImageExport
            )
            .fileExporter(
                isPresented: $isExportingDocumentationPDF,
                document: documentationPDFDocument,
                contentType: .pdf,
                defaultFilename: FiliusLocalization.t("project.filename.documentationPDF"),
                onCompletion: onDocumentationPDFExport
            )
            .fileExporter(
                isPresented: $isExportingDetailedReport,
                document: detailedReportDocument,
                contentType: .plainText,
                defaultFilename: FiliusLocalization.t("project.filename.detailedReport"),
                onCompletion: onDetailedReportExport
            )
            .fileExporter(
                isPresented: $isExportingPacketCapture,
                document: packetCaptureDocument,
                contentType: .tabSeparatedText,
                defaultFilename: FiliusLocalization.t("project.filename.packetCapture"),
                onCompletion: onPacketCaptureExport
            )
            .alert(item: $notice) { notice in
                Alert(
                    title: Text(notice.title),
                    message: Text(notice.message),
                    dismissButton: .default(Text(FiliusLocalization.t("ui.9ce3bd4224c8")))
                )
            }
    }
}
