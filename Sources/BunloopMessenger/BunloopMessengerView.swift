#if os(iOS)
import UIKit
import WebKit

public typealias BunloopInboxRouteHandler = @MainActor (String) async -> Bool

/// The host page must install the Bunloop website widget on an allowed origin.
public final class BunloopMessengerView: UIView, WKNavigationDelegate {
    private let page: URL
    private let browser: WKWebView

    public convenience init?(page: URL) {
        self.init(page: page, onInboxNavigate: nil)
    }

    public convenience init?(page: URL, onInboxNavigate: BunloopInboxRouteHandler?) {
        guard page.scheme == "https", page.host != nil, page.user == nil, page.password == nil else {
            return nil
        }
        self.init(trustedPage: page, onInboxNavigate: onInboxNavigate)
    }

    init(trustedPage: URL, onInboxNavigate: BunloopInboxRouteHandler? = nil) {
        page = trustedPage
        let configuration = WKWebViewConfiguration()
        if let onInboxNavigate {
            let inbox = InboxNavigation(page: page, navigate: onInboxNavigate)
            configuration.userContentController.addScriptMessageHandler(inbox, contentWorld: .page, name: "bunloopInbox")
            configuration.userContentController.addUserScript(WKUserScript(
                source: """
                window.__bunloopMessengerNavigateInbox = async (routeKey) => {
                    try {
                        return await window.webkit.messageHandlers.bunloopInbox.postMessage(routeKey) === true;
                    } catch {
                        return false;
                    }
                };
                """,
                injectionTime: .atDocumentStart,
                forMainFrameOnly: true
            ))
        }
        browser = WKWebView(frame: .zero, configuration: configuration)
        super.init(frame: .zero)
        addSubview(browser)
        browser.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        browser.frame = bounds
        browser.navigationDelegate = self
        browser.load(URLRequest(url: page))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Use init(page:)") }

    public func open() { browser.evaluateJavaScript("window.Bunloop?.open()") }
    public func close() { browser.evaluateJavaScript("window.Bunloop?.close()") }

    /// Wait for success before switching the host application's account.
    public func reset() async throws -> Bool {
        let result = try await browser.callAsyncJavaScript(
            "return await window.Bunloop.reset()",
            arguments: [:],
            in: nil,
            contentWorld: .page
        )
        return result as? Bool == true
    }

    public func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        if action.targetFrame?.isMainFrame == false { return .allow }
        guard let url = action.request.url else { return .cancel }
        if url == page { return .allow }
        if action.navigationType == .linkActivated && url.scheme == "https" {
            await UIApplication.shared.open(url)
        }
        return .cancel
    }
}

@MainActor
private final class InboxNavigation: NSObject, WKScriptMessageHandlerWithReply {
    let page: URL
    let navigate: BunloopInboxRouteHandler

    init(page: URL, navigate: @escaping BunloopInboxRouteHandler) {
        self.page = page
        self.navigate = navigate
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) async -> (Any?, String?) {
        guard message.frameInfo.isMainFrame,
              message.frameInfo.request.url == page,
              let key = message.body as? String,
              key.range(of: "\\A[a-z][a-zA-Z0-9]{0,79}\\z", options: .regularExpression) != nil
        else { return (false, nil) }
        return (await navigate(key), nil)
    }
}
#endif
