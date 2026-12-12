import AppKit
import WebKit

// Render a user-supplied page separately from the chat, with no chat bridge or stored cookies.
@MainActor
private final class PageReader: NSObject, WKNavigationDelegate {
    private let web: WKWebView
    private var failure: String?
    private var committed = false

    override init() {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.preferences.javaScriptCanOpenWindowsAutomatically = false
        config.mediaTypesRequiringUserActionForPlayback = .all
        web = WKWebView(frame: NSRect(x: 0, y: 0, width: 1000, height: 800), configuration: config)
        super.init()
        web.navigationDelegate = self
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = action.request.url, ["http", "https"].contains(url.scheme),
              url.user == nil, url.password == nil, action.targetFrame != nil else {
            decisionHandler(.cancel)
            return
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse,
                 decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        if response.isForMainFrame {
            if let http = response.response as? HTTPURLResponse, http.statusCode >= 400 {
                failure = "페이지를 열 수 없습니다 (HTTP \(http.statusCode))."
            } else if !["text/html", "application/xhtml+xml"].contains(response.response.mimeType) {
                failure = "웹페이지를 불러오는 도중 문서 형식이 바뀌었습니다."
            }
        }
        decisionHandler(failure == nil ? .allow : .cancel)
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) { committed = true }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        if (error as NSError).code != NSURLErrorCancelled { failure = error.localizedDescription }
    }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        if (error as NSError).code != NSURLErrorCancelled { failure = error.localizedDescription }
    }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { failure = "페이지 렌더링이 중단되었습니다." }

    private let extract = #"""
        if (document.readyState === 'loading' || !document.body) return null;
        const region = document.querySelector('dialog[open] article') ||
            document.querySelector('main,[role="main"]') || document.querySelector('article') || document.body;
        const text = region.getClientRects().length ? region.innerText.trim().slice(0, 80000) : '';
        if (!text || /^(loading|불러오는 중|로딩 중)[\s.…]*$/i.test(text)) return null;
        if (document.querySelector('#challenge-running,#challenge-stage,form#challenge-form') ||
            /^(just a moment|잠시만 기다리)/i.test(document.title)) return {error: '사이트에서 접속 확인을 요청했습니다.'};
        return {title: document.title.slice(0, 200), url: location.href, text};
        """#

    func read(_ url: URL) async throws -> [String: String] {
        web.load(URLRequest(url: url, timeoutInterval: 14))
        defer { web.stopLoading() }
        let clock = ContinuousClock()
        let end = clock.now + .seconds(18)
        let caller = getppid()
        var last: [String: String]?
        var stableSince = clock.now
        while clock.now < end {
            if caller == 1 || getppid() != caller { throw CancellationError() }
            if let failure { return ["error": failure] }
            if committed {
                let value = try? await web.callAsyncJavaScript(extract, arguments: [:], in: nil, contentWorld: .defaultClient)
                if let page = value as? [String: String] {
                    if page["error"] != nil { return page }
                    if page != last { last = page; stableSince = clock.now }
                    if clock.now - stableSince >= .seconds(1) { return page }
                } else { last = nil }
            }
            try await Task.sleep(for: .milliseconds(300))
        }
        return last ?? ["error": "페이지를 렌더링했지만 시간 내에 읽을 수 있는 본문이 나타나지 않았습니다."]
    }
}

@main
private struct ReaderCommand {
    @MainActor static func main() async {
        guard CommandLine.arguments.count == 2, let url = URL(string: CommandLine.arguments[1]),
              ["http", "https"].contains(url.scheme), url.host != nil, url.user == nil, url.password == nil else { exit(2) }
        NSApplication.shared.setActivationPolicy(.prohibited)
        do {
            let page = try await PageReader().read(url)
            FileHandle.standardOutput.write(try JSONEncoder().encode(page))
            exit(page["error"] == nil ? 0 : 1)
        } catch {
            FileHandle.standardError.write(Data(error.localizedDescription.utf8))
            exit(1)
        }
    }
}
