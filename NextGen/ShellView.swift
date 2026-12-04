import SwiftUI
import WebKit
import UIKit

private let siteURL = URL(string: "https://nextgenlearninguk.com/")!
private let bgUIColor = UIColor(red: 0.106, green: 0.075, blue: 0.247, alpha: 1)   // #1B1340, the site's deep purple
private let bg = Color(bgUIColor)
private let gold = Color(red: 0.961, green: 0.784, blue: 0.298)                       // #F5C84C, the site's yellow

struct ShellView: View {
    @StateObject private var model = ShellModel()

    var body: some View {
        ZStack {
            bg.ignoresSafeArea()
            WebContainer(webView: model.webView)
            if model.isLoading && !model.hasLoadedOnce && !model.failed {
                ProgressView().tint(gold).scaleEffect(1.4)
            }
            if model.failed && !model.hasLoadedOnce {
                VStack(spacing: 14) {
                    Image(systemName: "wifi.slash")
                        .font(.system(size: 36, weight: .light))
                        .foregroundColor(gold)
                    Text("You're offline")
                        .font(.system(size: 24, weight: .heavy, design: .rounded))
                        .foregroundColor(.white)
                    Text("Next Gen needs an internet connection for lessons, quizzes and mock exams. Check your connection and try again.")
                        .font(.system(size: 15))
                        .multilineTextAlignment(.center)
                        .foregroundColor(.white.opacity(0.7))
                        .padding(.horizontal, 32)
                    Button("Try again") { model.load() }
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .padding(.horizontal, 30)
                        .padding(.vertical, 12)
                        .background(gold)
                        .foregroundColor(Color(red: 0.12, green: 0.08, blue: 0.3))
                        .clipShape(Capsule())
                }
                .padding()
            }
        }
    }
}

struct WebContainer: UIViewRepresentable {
    let webView: WKWebView
    func makeUIView(context: Context) -> WKWebView { webView }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

/// Keeps the script-message handler from retaining the model.
private final class WeakHandler: NSObject, WKScriptMessageHandler {
    weak var target: WKScriptMessageHandler?
    init(_ target: WKScriptMessageHandler) { self.target = target }
    func userContentController(_ c: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(c, didReceive: message)
    }
}

final class ShellModel: NSObject, ObservableObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
    @Published var isLoading = true
    @Published var failed = false
    @Published var hasLoadedOnce = false

    let webView: WKWebView
    private let store = IAPStore()
    private let refresh = UIRefreshControl()

    override init() {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []   // lesson narration and videos can start on their own
        config.websiteDataStore = .default()
        config.applicationNameForUserAgent = "NextGenApp/1.0"
        let controller = WKUserContentController()
        config.userContentController = controller
        webView = WKWebView(frame: .zero, configuration: config)
        super.init()
        // Exposes window.webkit.messageHandlers.ngIap to the page: that is how the site knows
        // it is inside the iPhone app, uses Apple In-App Purchase and hides web-only features.
        controller.add(WeakHandler(self), name: "ngIap")
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.isOpaque = false
        webView.backgroundColor = bgUIColor
        webView.scrollView.backgroundColor = bgUIColor
        webView.allowsBackForwardNavigationGestures = true
        webView.allowsLinkPreview = false
        refresh.tintColor = UIColor(red: 0.961, green: 0.784, blue: 0.298, alpha: 1)
        refresh.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)
        webView.scrollView.refreshControl = refresh
        load()
    }

    /// Screenshot runs only: `-startURL <Next Gen page> -scrollText <heading>` (launch arguments). Ignored for anything else.
    private var startURL: URL {
        if let s = UserDefaults.standard.string(forKey: "startURL"), let u = URL(string: s),
           let host = u.host?.lowercased(), host == "nextgenlearninguk.com" { return u }
        return siteURL
    }
    private var scrolled = false

    func load() {
        failed = false
        isLoading = true
        let target = webView.url ?? startURL
        webView.load(URLRequest(url: target, cachePolicy: .reloadRevalidatingCacheData, timeoutInterval: 30))
    }

    @objc private func pullToRefresh() {
        if webView.url == nil { load() } else { webView.reload() }
    }

    // MARK: Which addresses stay inside the app

    private func isInternal(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        let allowed = ["nextgenlearninguk.com", "base44.app", "base44.com"]
        return allowed.contains { host == $0 || host.hasSuffix("." + $0) }
    }

    func webView(_ webView: WKWebView,
                 decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = navigationAction.request.url else { decisionHandler(.allow); return }
        let scheme = url.scheme?.lowercased() ?? ""
        if scheme == "about" || scheme == "blob" || scheme == "data" { decisionHandler(.allow); return }
        guard scheme == "http" || scheme == "https" else {
            // mailto:, tel:, itms-apps: and similar open in the right app
            UIApplication.shared.open(url)
            decisionHandler(.cancel)
            return
        }
        // Embedded frames (lesson videos, players) are left alone.
        if navigationAction.targetFrame?.isMainFrame == false { decisionHandler(.allow); return }
        if isInternal(url) { decisionHandler(.allow); return }
        // Everything else (Apple subscription settings, Terms of Use, YouTube, social links) opens outside the app.
        UIApplication.shared.open(url)
        decisionHandler(.cancel)
    }

    func webView(_ webView: WKWebView,
                 createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction,
                 windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = navigationAction.request.url {
            if isInternal(url) { webView.load(URLRequest(url: url)) } else { UIApplication.shared.open(url) }
        }
        return nil
    }

    // MARK: Load state

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        isLoading = false
        failed = false
        hasLoadedOnce = true
        refresh.endRefreshing()
        if !scrolled, let text = UserDefaults.standard.string(forKey: "scrollText"), !text.isEmpty {
            scrolled = true
            let safe = text.replacingOccurrences(of: "\\", with: "").replacingOccurrences(of: "'", with: "\\'")
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
                let js = "(function(){var t='\(safe)';var el=[].slice.call(document.querySelectorAll('h1,h2,h3')).find(function(e){return e.textContent.indexOf(t)>=0;});if(el){el.scrollIntoView({block:'start'});window.scrollBy(0,-90);}})();"
                self?.webView.evaluateJavaScript(js, completionHandler: nil)
            }
        }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { handle(error) }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { handle(error) }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        webView.reload()
    }

    private func handle(_ error: Error) {
        refresh.endRefreshing()
        if (error as NSError).code == NSURLErrorCancelled { return }
        isLoading = false
        failed = true
    }

    // MARK: JavaScript dialogs (alert / confirm / prompt used by the site)

    private func topController() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        var top = scene?.windows.first(where: { $0.isKeyWindow })?.rootViewController
        while let next = top?.presentedViewController { top = next }
        return top
    }

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler() })
        if let top = topController() { top.present(alert, animated: true) } else { completionHandler() }
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in completionHandler(false) })
        alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler(true) })
        if let top = topController() { top.present(alert, animated: true) } else { completionHandler(false) }
    }

    func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String, defaultText: String?,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (String?) -> Void) {
        let alert = UIAlertController(title: nil, message: prompt, preferredStyle: .alert)
        alert.addTextField { $0.text = defaultText }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in completionHandler(nil) })
        alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler(alert.textFields?.first?.text) })
        if let top = topController() { top.present(alert, animated: true) } else { completionHandler(nil) }
    }

    // MARK: Purchase bridge

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        // Only the Next Gen site itself may talk to the purchase bridge.
        guard let host = message.frameInfo.request.url?.host?.lowercased(),
              host == "nextgenlearninguk.com" || host.hasSuffix(".nextgenlearninguk.com") || host.hasSuffix("base44.app") else { return }
        guard let body = message.body as? [String: Any],
              let rawId = body["id"] as? String,
              let action = body["action"] as? String else { return }
        let id = rawId.filter { $0.isLetter || $0.isNumber }
        Task { @MainActor in
            let result: [String: Any]
            switch action {
            case "products": result = await self.store.products()
            case "purchase": result = await self.store.purchase(body["productId"] as? String ?? "", token: body["token"] as? String ?? "")
            case "restore": result = await self.store.restore()
            case "sync": result = await self.store.entitlements()
            default: result = ["error": "unknown_action"]
            }
            self.reply(id, result)
        }
    }

    private func reply(_ id: String, _ payload: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: payload),
              let json = String(data: data, encoding: .utf8) else { return }
        webView.evaluateJavaScript("window.__ngIapReply && window.__ngIapReply('\(id)', \(json));", completionHandler: nil)
    }
}
