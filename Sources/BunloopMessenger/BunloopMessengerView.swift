#if os(iOS)
import UIKit
import WebKit

/// The host page must install the Bunloop website widget on an allowed origin.
public final class BunloopMessengerView: UIView, WKNavigationDelegate {
    private let page: URL
    private let browser = WKWebView()

    public convenience init?(page: URL) {
        guard page.scheme == "https", page.host != nil, page.user == nil, page.password == nil else {
            return nil
        }
        self.init(trustedPage: page)
    }

    init(trustedPage: URL) {
        page = trustedPage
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
#endif
