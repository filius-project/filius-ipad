import SwiftUI
import UIKit
import WebKit

enum RuntimeHTMLDocumentIsolation {
    private static let policy = "default-src 'none'; img-src data: blob:; style-src 'unsafe-inline'; font-src data:; media-src data: blob:"

    static func document(containing deliveredHTML: String) -> String {
        let meta = "<meta http-equiv=\"Content-Security-Policy\" content=\"\(policy)\">"

        if let headStart = deliveredHTML.range(of: "<head", options: .caseInsensitive),
           let headEnd = deliveredHTML.range(
               of: ">",
               range: headStart.lowerBound..<deliveredHTML.endIndex
           ) {
            var document = deliveredHTML
            document.insert(contentsOf: meta, at: headEnd.upperBound)
            return document
        }

        if let htmlStart = deliveredHTML.range(of: "<html", options: .caseInsensitive),
           let htmlEnd = deliveredHTML.range(
               of: ">",
               range: htmlStart.lowerBound..<deliveredHTML.endIndex
           ) {
            var document = deliveredHTML
            document.insert(contentsOf: "<head>\(meta)</head>", at: htmlEnd.upperBound)
            return document
        }

        let document = "<!doctype html><html><head>\(meta)</head><body>\(deliveredHTML)</body></html>"
        return document
    }
}

struct RuntimeHTMLWebView: UIViewRepresentable {
    let html: String
    let currentAddress: String
    let onSimulatedRequest: (TopologyRuntimeWebBrowserRequest) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onSimulatedRequest: onSimulatedRequest)
    }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false

        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = false
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.backgroundColor = .clear
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        context.coordinator.onSimulatedRequest = onSimulatedRequest
        context.coordinator.currentAddress = currentAddress
        guard context.coordinator.loadedHTML != html
            || context.coordinator.loadedAddress != currentAddress
        else { return }

        context.coordinator.loadedHTML = html
        context.coordinator.loadedAddress = currentAddress
        webView.loadHTMLString(
            RuntimeHTMLDocumentIsolation.document(containing: html),
            baseURL: URL(string: currentAddress)
        )
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        var loadedHTML: String?
        var loadedAddress: String?
        var currentAddress = ""
        var onSimulatedRequest: (TopologyRuntimeWebBrowserRequest) -> Void

        init(onSimulatedRequest: @escaping (TopologyRuntimeWebBrowserRequest) -> Void) {
            self.onSimulatedRequest = onSimulatedRequest
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
        ) {
            guard navigationAction.targetFrame?.isMainFrame != false,
                  let url = navigationAction.request.url
            else {
                decisionHandler(.cancel)
                return
            }
            guard url.scheme?.lowercased() != "about" else {
                decisionHandler(.allow)
                return
            }
            guard let address = simulatedAddress(for: url),
                  let request = simulatedRequest(
                    from: navigationAction.request,
                    address: address
                  )
            else {
                decisionHandler(.cancel)
                return
            }
            onSimulatedRequest(request)
            decisionHandler(.cancel)
        }

        private func simulatedAddress(for url: URL) -> String? {
            if url.scheme?.lowercased() == "http" {
                return url.absoluteString
            }
            guard let base = URL(string: currentAddress),
                  let resolved = URL(string: url.relativeString, relativeTo: base)?.absoluteURL,
                  resolved.scheme?.lowercased() == "http"
            else { return nil }
            return resolved.absoluteString
        }

        private func simulatedRequest(
            from request: URLRequest,
            address: String
        ) -> TopologyRuntimeWebBrowserRequest? {
            let method = request.httpMethod?.uppercased() ?? "GET"
            guard method == "GET" || method == "POST" else { return nil }
            guard method == "POST" else {
                return TopologyRuntimeWebBrowserRequest(address: address)
            }
            guard let body = request.httpBody,
                  body.count <= TopologyRuntimeWebBrowserRequest.maximumBodySize
            else { return nil }
            return TopologyRuntimeWebBrowserRequest(
                address: address,
                method: method,
                body: body
            )
        }
    }
}
