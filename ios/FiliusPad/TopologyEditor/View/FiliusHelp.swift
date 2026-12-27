import SwiftUI
import UIKit
import WebKit

/// Things in the interface that have a short explanation (long-press or right-click
/// "What is this?") and a matching place in the offline handbook.
enum FiliusHelpTopic: String, CaseIterable, Identifiable {
    case pc
    case notebook
    case networkSwitch
    case router
    case gateway
    case remoteLink
    case select
    case cable
    case lens

    var id: String { rawValue }

    init?(kind: TopologyNodeKind) {
        switch kind {
        case .pc: self = .pc
        case .notebook: self = .notebook
        case .networkSwitch: self = .networkSwitch
        case .router: self = .router
        case .gateway: self = .gateway
        case .remoteLink: self = .remoteLink
        case .unsupported: return nil
        }
    }

    var title: String { FiliusLocalization.t("help.topic.\(rawValue).title") }
    var summary: String { FiliusLocalization.t("help.topic.\(rawValue).summary") }

    var systemImage: String {
        switch self {
        case .pc: "desktopcomputer"
        case .notebook: "laptopcomputer"
        case .networkSwitch: "rectangle.connected.to.line.below"
        case .router: "wifi.router"
        case .gateway: "globe"
        case .remoteLink: "point.3.connected.trianglepath.dotted"
        case .select: FiliusSymbol.select.rawValue
        case .cable: FiliusSymbol.cable.rawValue
        case .lens: "square.3.layers.3d"
        }
    }

    /// Where the handbook explains this topic in more detail.
    var handbookPage: FiliusHandbookPage {
        switch self {
        case .pc: FiliusHandbookPage(page: "devices", anchor: "device-pc")
        case .notebook: FiliusHandbookPage(page: "devices", anchor: "device-notebook")
        case .networkSwitch: FiliusHandbookPage(page: "devices", anchor: "device-switch")
        case .router: FiliusHandbookPage(page: "devices", anchor: "device-router")
        case .gateway: FiliusHandbookPage(page: "devices", anchor: "device-gateway")
        case .remoteLink: FiliusHandbookPage(page: "devices", anchor: "device-remote-link")
        case .cable: FiliusHandbookPage(page: "devices", anchor: "device-cable")
        case .select: FiliusHandbookPage(page: "design")
        case .lens: FiliusHandbookPage(page: "simulation")
        }
    }
}

/// A page of the bundled handbook (generated from the filius.app docs by
/// ios/scripts/generate_offline_help.py). Works without internet.
struct FiliusHandbookPage: Identifiable, Hashable {
    var page: String = "index"
    var anchor: String?

    var id: String { page + "#" + (anchor ?? "") }

    static let home = FiliusHandbookPage()

    static func forContext(_ context: TopologyProductHelpContext) -> FiliusHandbookPage {
        switch context {
        case .design: FiliusHandbookPage(page: "design")
        case .documentation: FiliusHandbookPage(page: "interface")
        case .simulation: FiliusHandbookPage(page: "simulation")
        }
    }

    /// The bundled file for the app's language, falling back to English, then to the start page.
    func fileURL(languageCode: String = FiliusLocalization.resolvedLanguageCode(), bundle: Bundle = .main) -> URL? {
        guard let root = bundle.url(forResource: "Help", withExtension: nil) else { return nil }
        for code in [languageCode, FiliusLocalization.fallbackLanguageCode] {
            for name in [page, "index"] {
                let url = root.appendingPathComponent(code).appendingPathComponent(name + ".html")
                if FileManager.default.fileExists(atPath: url.path) {
                    guard name == page, let anchor, !anchor.isEmpty,
                          var components = URLComponents(url: url, resolvingAgainstBaseURL: false)
                    else { return url }
                    components.fragment = anchor
                    return components.url ?? url
                }
            }
        }
        return nil
    }

    static var helpRootURL: URL? { Bundle.main.url(forResource: "Help", withExtension: nil) }
}

/// The offline handbook in a sheet: a local web view with Back and Contents.
struct FiliusHandbookView: View {
    let startPage: FiliusHandbookPage
    /// Inside another navigation stack (e.g. pushed from the help sheet) it shows no own Done button.
    var embedded = false

    @Environment(\.dismiss) private var dismiss
    @StateObject private var browser = FiliusHandbookBrowser()

    var body: some View {
        if embedded {
            content
        } else {
            NavigationStack { content }
        }
    }

    private var content: some View {
        Group {
            if let url = startPage.fileURL() {
                FiliusHandbookWebView(url: url, browser: browser)
                    .ignoresSafeArea(edges: .bottom)
            } else {
                ContentUnavailableView(
                    FiliusLocalization.t("handbook.unavailable"),
                    systemImage: "book.closed"
                )
            }
        }
        .navigationTitle(browser.title.isEmpty ? FiliusLocalization.t("handbook.title") : browser.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // Pushed from the help sheet, the leading side belongs to the system back button.
            ToolbarItemGroup(placement: embedded ? .topBarTrailing : .topBarLeading) {
                Button {
                    browser.goBack()
                } label: {
                    Label(FiliusLocalization.t("handbook.back"), systemImage: "chevron.backward")
                        .labelStyle(.titleAndIcon)
                }
                .disabled(!browser.canGoBack)
                .accessibilityIdentifier("handbook.back")

                Button {
                    if let url = FiliusHandbookPage.home.fileURL() { browser.load(url) }
                } label: {
                    Label(FiliusLocalization.t("handbook.contents"), systemImage: "list.bullet")
                        .labelStyle(.titleAndIcon)
                }
                .accessibilityIdentifier("handbook.contents")
            }
            if !embedded {
                ToolbarItem(placement: .confirmationAction) {
                    Button(FiliusLocalization.t("ui.44424b18700e")) { dismiss() }
                        .accessibilityIdentifier("handbook.close")
                }
            }
        }
        .accessibilityIdentifier("handbook.sheet")
    }
}

@MainActor
final class FiliusHandbookBrowser: NSObject, ObservableObject, WKNavigationDelegate {
    @Published var canGoBack = false
    @Published var title = ""
    weak var webView: WKWebView?

    func load(_ url: URL) {
        guard let root = FiliusHandbookPage.helpRootURL else { return }
        webView?.loadFileURL(url, allowingReadAccessTo: root)
    }

    func goBack() {
        webView?.goBack()
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        canGoBack = webView.canGoBack
        title = webView.title ?? ""
    }

    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void
    ) {
        guard let url = navigationAction.request.url else {
            decisionHandler(.cancel)
            return
        }
        if url.isFileURL {
            decisionHandler(.allow)
            return
        }
        // Website links (filius.app, GitHub, mail) leave the app; the handbook itself stays offline.
        if navigationAction.navigationType == .linkActivated {
            UIApplication.shared.open(url)
        }
        decisionHandler(.cancel)
    }
}

struct FiliusHandbookWebView: UIViewRepresentable {
    let url: URL
    let browser: FiliusHandbookBrowser

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = browser
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.allowsBackForwardNavigationGestures = true
        webView.accessibilityIdentifier = "handbook.web"
        browser.webView = webView
        browser.load(url)
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

/// "What is this?": a short explanation of one device or tool, with a link into the handbook.
struct FiliusItemHelpSheet: View {
    let topic: FiliusHelpTopic

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 14) {
                        Image(systemName: topic.systemImage)
                            .font(.system(size: 26, weight: .medium))
                            .foregroundStyle(FiliusTheme.ink)
                            .frame(width: 56, height: 56)
                            .background(FiliusTheme.ink.opacity(0.07), in: RoundedRectangle(cornerRadius: FiliusTheme.Radius.button, style: .continuous))
                            .accessibilityHidden(true)
                        Text(topic.title)
                            .font(.title2.weight(.semibold))
                            .foregroundStyle(FiliusTheme.ink)
                    }
                    Text(topic.summary)
                        .font(.body)
                        .foregroundStyle(FiliusTheme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    NavigationLink {
                        FiliusHandbookView(startPage: topic.handbookPage, embedded: true)
                    } label: {
                        Label(FiliusLocalization.t("handbook.openTopic"), systemImage: "book")
                            .foregroundStyle(FiliusTheme.panel)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(FiliusTheme.link)
                    .accessibilityIdentifier("itemHelp.handbook")
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(FiliusTheme.canvasBackground)
            .navigationTitle(FiliusLocalization.t("help.whatIsThis"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(FiliusLocalization.t("ui.44424b18700e")) { dismiss() }
                        .accessibilityIdentifier("itemHelp.close")
                }
            }
        }
        .accessibilityIdentifier("itemHelp.sheet.\(topic.rawValue)")
    }
}

extension View {
    /// Long-press (or right-click on a Mac) adds "What is this?" for a device or tool.
    func filiusHelpMenu(_ topic: FiliusHelpTopic, show: @escaping (FiliusHelpTopic) -> Void) -> some View {
        contextMenu {
            Button(FiliusLocalization.t("help.whatIsThis.named", topic.title), systemImage: "questionmark.circle") {
                show(topic)
            }
        }
    }
}

/// Keeps the help sheets out of the editor's already long modifier chain.
struct FiliusHelpPresentation: ViewModifier {
    @Binding var topic: FiliusHelpTopic?
    @Binding var isShowingHandbook: Bool

    func body(content: Content) -> some View {
        content
            .sheet(item: $topic) { topic in
                FiliusItemHelpSheet(topic: topic)
                    .presentationDetents([.medium, .large])
            }
            .sheet(isPresented: $isShowingHandbook) {
                FiliusHandbookView(startPage: .home)
            }
    }
}
