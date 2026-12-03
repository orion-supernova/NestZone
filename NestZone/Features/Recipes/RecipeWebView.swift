import SwiftUI
import WebKit

/// What the browser's chrome reads off the page and asks of it. Owned by the
/// screen, handed to the web view, so the bar's buttons are a plain object and
/// not a pile of bindings.
@MainActor @Observable
final class RecipeWebController {
    var canGoBack = false
    var canGoForward = false
    var isLoading = false
    var progress = 0.0

    fileprivate(set) weak var webView: WKWebView?

    func goBack() { webView?.goBack() }
    func goForward() { webView?.goForward() }

    /// The page in front of the person, read by `RecipePageSnapshot.script`.
    func snapshot() async -> RecipePageSnapshot? {
        guard let webView else { return nil }
        // The page's own scripts live in the page world; this one runs in the
        // app's, so a page cannot see it or forge what it returns.
        // Ten seconds at most, so a page that never answers cannot leave the
        // button spinning.
        let result = try? await Deadline.run(.seconds(10)) { @MainActor in
            try await webView.evaluateJavaScript(
                RecipePageSnapshot.script, in: nil, contentWorld: .defaultClient
            ) as? String
        }
        guard var snapshot = RecipePageSnapshot(json: result) else { return nil }
        // The address is the web view's, never the page's own claim.
        guard let current = webView.url else { return nil }
        snapshot.url = current.absoluteString
        return snapshot
    }
}

/// Which pages the browser may show: http(s), on a recipe site's domain or a
/// subdomain of one. Everything else goes to Safari, never into the app.
enum RecipeSiteRules {
    static func allows(_ url: URL, domains: [String]) -> Bool {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
              let host = url.host()?.lowercased() else { return false }
        return domains.contains { domain in
            let wanted = domain.lowercased()
            return host == wanted || host.hasSuffix("." + wanted)
        }
    }
}

/// A `WKWebView` held to the recipe sites.
///
/// **The allowlist.** Every navigation passes through `decidePolicyFor`:
/// an allowed domain loads here; a link to anything else (another domain, a
/// `target="_blank"`, `window.open`, `mailto:`, an app-store link) opens in
/// Safari and never in this view; a frame (an ad, an embed) on another domain
/// is refused outright. There is no address bar.
///
/// **No pop-ups.** JavaScript alerts, confirms and prompts are answered with
/// nothing, and a page that opens a window gets the link, not a window.
///
/// **No saved state.** The data store is non-persistent: cookies and storage
/// last until the browser closes, so nothing a recipe site sets stays on the
/// phone or follows the household from one site to the next. The price is a
/// cookie banner on every visit, which is a tap.
struct RecipeWebView: UIViewRepresentable {
    let url: URL
    let allowedDomains: [String]
    let controller: RecipeWebController

    func makeCoordinator() -> Coordinator { Coordinator(domains: allowedDomains, controller: controller) }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
        configuration.mediaTypesRequiringUserActionForPlayback = .all
        configuration.allowsInlineMediaPlayback = true

        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = true
        webView.backgroundColor = .clear
        webView.isOpaque = false
        context.coordinator.attach(webView)
        controller.webView = webView
        webView.load(URLRequest(url: url))
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        context.coordinator.domains = allowedDomains
    }

    static func dismantleUIView(_ webView: WKWebView, coordinator: Coordinator) {
        webView.stopLoading()
        webView.navigationDelegate = nil
        webView.uiDelegate = nil
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        var domains: [String]
        private let controller: RecipeWebController
        private var observers: [NSKeyValueObservation] = []

        init(domains: [String], controller: RecipeWebController) {
            self.domains = domains
            self.controller = controller
        }

        func attach(_ webView: WKWebView) {
            observers = [
                webView.observe(\.canGoBack, options: [.initial, .new]) { [controller] view, _ in
                    MainActor.assumeIsolated { controller.canGoBack = view.canGoBack }
                },
                webView.observe(\.canGoForward, options: [.initial, .new]) { [controller] view, _ in
                    MainActor.assumeIsolated { controller.canGoForward = view.canGoForward }
                },
                webView.observe(\.isLoading, options: [.initial, .new]) { [controller] view, _ in
                    MainActor.assumeIsolated { controller.isLoading = view.isLoading }
                },
                webView.observe(\.estimatedProgress, options: [.new]) { [controller] view, _ in
                    MainActor.assumeIsolated { controller.progress = view.estimatedProgress }
                },
            ]
        }

        // MARK: Navigation

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction
        ) async -> WKNavigationActionPolicy {
            guard let url = navigationAction.request.url else { return .cancel }
            let frame = navigationAction.targetFrame

            // A new window (`target="_blank"`, `window.open`).
            let linked = navigationAction.navigationType == .linkActivated
            if frame == nil {
                route(url, in: webView, linked: linked)
                return .cancel
            }
            if url.scheme?.lowercased() == "about" { return .allow }
            if RecipeSiteRules.allows(url, domains: domains) { return .allow }
            // A frame on another domain is an ad or an embed: refused, and
            // not worth sending anybody to Safari for.
            if frame?.isMainFrame == true, linked { openOutside(url) }
            return .cancel
        }

        /// A link that wants its own window: here if it is a recipe site's,
        /// Safari if not.
        private func route(_ url: URL, in webView: WKWebView, linked: Bool) {
            if RecipeSiteRules.allows(url, domains: domains) {
                webView.load(URLRequest(url: url))
            } else if linked {
                openOutside(url)
            }
        }

        /// Only a link the person tapped, and only to the web or a mail
        /// address: a script or a redirect never opens Safari or another app.
        private func openOutside(_ url: URL) {
            guard let scheme = url.scheme?.lowercased(),
                  ["http", "https", "mailto"].contains(scheme) else { return }
            UIApplication.shared.open(url)
        }

        // MARK: UI: no pop-ups

        func webView(
            _ webView: WKWebView,
            createWebViewWith configuration: WKWebViewConfiguration,
            for navigationAction: WKNavigationAction,
            windowFeatures: WKWindowFeatures
        ) -> WKWebView? {
            if let url = navigationAction.request.url {
                route(url, in: webView, linked: navigationAction.navigationType == .linkActivated)
            }
            return nil
        }

        func webView(
            _ webView: WKWebView,
            runJavaScriptAlertPanelWithMessage message: String,
            initiatedByFrame frame: WKFrameInfo
        ) async {}

        func webView(
            _ webView: WKWebView,
            runJavaScriptConfirmPanelWithMessage message: String,
            initiatedByFrame frame: WKFrameInfo
        ) async -> Bool { false }

        func webView(
            _ webView: WKWebView,
            runJavaScriptTextInputPanelWithPrompt prompt: String,
            defaultText: String?,
            initiatedByFrame frame: WKFrameInfo
        ) async -> String? { nil }

        func webView(
            _ webView: WKWebView,
            decideMediaCapturePermissionsFor origin: WKSecurityOrigin,
            initiatedBy frame: WKFrameInfo,
            type: WKMediaCaptureType
        ) async -> WKPermissionDecision { .deny }
    }
}
