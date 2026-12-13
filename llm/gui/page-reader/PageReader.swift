import AppKit
import WebKit

// Render a user-supplied page separately from the chat, with no chat bridge or stored cookies.
@MainActor
private final class PageReader: NSObject, WKNavigationDelegate {
    private let web: WKWebView
    private var failure: String?
    private var committed = false

    private var navigationOrigin: URL?

    static func sameOrigin(_ a: URL, _ b: URL) -> Bool {
        func port(_ url: URL) -> Int { url.port ?? (url.scheme == "https" ? 443 : 80) }
        return a.scheme == b.scheme && a.host?.lowercased() == b.host?.lowercased() && port(a) == port(b)
    }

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
        if action.targetFrame?.isMainFrame == true, let origin = navigationOrigin,
           (!Self.sameOrigin(url, origin) || action.request.httpMethod != "GET") {
            failure = "같은 사이트의 문서 링크만 읽을 수 있습니다."
            decisionHandler(.cancel)
            return
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse,
                 decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        if response.isForMainFrame {
            if let origin = navigationOrigin, let url = response.response.url, !Self.sameOrigin(origin, url) {
                failure = "하위 문서가 외부 사이트로 이동했습니다."
            } else if let http = response.response as? HTTPURLResponse, http.statusCode >= 400 {
                failure = "페이지를 열 수 없습니다 (HTTP \(http.statusCode))."
            } else if !["text/html", "application/xhtml+xml", "text/plain", "text/markdown"].contains(response.response.mimeType) {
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
        if (document.querySelector('#challenge-running,#challenge-stage,form#challenge-form') ||
            /^(just a moment|잠시만 기다리)/i.test(document.title)) return {error: '사이트에서 접속 확인을 요청했습니다.'};
        const dialog = document.querySelector('dialog[open]');
        const region = dialog || document.querySelector('main,[role="main"]') || document.querySelector('article') || document.body;
        const text = region.getClientRects().length ? region.innerText.trim().slice(0, 80000) : '';
        if (!text || /^(loading|불러오는 중|로딩 중)[\s.…]*$/i.test(text)) return null;
        const links = [];
        if (discover) {
            const seen = new Set();
            const areas = [region, ...document.querySelectorAll('nav,[role="navigation"]')];
            for (const area of areas) {
                for (const a of area.querySelectorAll('a[href]')) {
                    if (links.length >= 64) break;
                    if (!a.getClientRects().length || a.hasAttribute('download') || a.closest('form') ||
                        a.getAttribute('aria-disabled') === 'true' || /\b(?:nofollow|logout)\b/i.test(a.rel)) continue;
                    let u; try { u = new URL(a.href, document.baseURI); } catch { continue; }
                    if (u.origin !== location.origin || u.username || u.password || u.href === location.href || seen.has(u.href)) continue;
                    if (u.hash && !/^#(?:\/|!)/.test(u.hash)) u.hash = '';
                    if (u.href === location.href || u.hash === '#/' && u.pathname === location.pathname ||
                        /\/(?:login|logout|sign-?(?:in|out|up)|admin|account|delete|edit|cart|checkout)(?:[/?#]|$)/i.test(u.href) ||
                        /\.(?:pdf|zip|png|jpe?g|svg|webp|gif|mp[34]|js|css|xml|json)(?:$|[?#])/i.test(u.href)) continue;
                    const title = (a.getAttribute('aria-label') || a.innerText || a.title || '').trim().replace(/\s+/g,' ').slice(0,160);
                    if (title && !seen.has(u.href)) { seen.add(u.href); links.push({url:u.href, title}); }
                }
            }
        }
        const heading = dialog?.querySelector('h1,h2')?.innerText?.trim();
        return {title: (heading || document.title).slice(0,200), url: location.href, text, links};
        """#

    private func snapshot(discover: Bool = false, differentFrom previous: String? = nil) async throws -> [String: Any] {
        let clock = ContinuousClock()
        let end = clock.now + .seconds(16)
        let caller = getppid()
        var last: [String: Any]?
        var stableSince = clock.now
        while clock.now < end {
            if caller == 1 || getppid() != caller { throw CancellationError() }
            if let failure { return ["error": failure] }
            if committed {
                let value = try? await web.callAsyncJavaScript(extract, arguments: ["discover": discover], in: nil, contentWorld: .defaultClient)
                if let page = value as? [String: Any] {
                    if page["error"] != nil { return page }
                    if let text = page["text"] as? String, text != previous {
                        if last?["text"] as? String != text || last?["url"] as? String != page["url"] as? String {
                            stableSince = clock.now
                        }
                        last = page
                        if clock.now - stableSince >= .seconds(1) { return page }
                    } else { last = nil }
                } else { last = nil }
            }
            try await Task.sleep(for: .milliseconds(300))
        }
        return last ?? ["error": "시간 내에 문서 본문이 나타나지 않았습니다."]
    }

    func read(_ url: URL, discover: Bool, child: URL?) async throws -> [String: Any] {
        defer { web.stopLoading() }
        var start = url
        if let child {
            guard Self.sameOrigin(url, child) else { return ["error": "외부 사이트 링크입니다."] }
            navigationOrigin = url
            if child.fragment == nil || child.path != url.path || child.query != url.query { start = child }
        }
        web.load(URLRequest(url: start, timeoutInterval: 14))
        let first = try await snapshot(discover: discover)
        guard first["error"] == nil, let child, start != child, let original = first["text"] as? String else { return first }
        // Some hash links open a record dialog and never change location.href.
        let activate = #"""
            const quiet = document.querySelector('button#gateQuiet');
            const splash = quiet?.closest('[role="dialog"]');
            if (quiet?.getClientRects().length && quiet.innerText.trim() === '소리 없이 입장' &&
                splash?.innerText.includes('배경음악')) {
                quiet.click();
                await new Promise(resolve => setTimeout(resolve, 850));
            }
            const anchors = [...document.querySelectorAll('a[href]')].filter(a =>
                a.href === target && a.getClientRects().length && !a.hasAttribute('download') && !a.closest('form'));
            for (const a of anchors) {
                a.scrollIntoView({block:'center'});
                const r = a.getBoundingClientRect();
                const hit = document.elementFromPoint(r.left + r.width/2, r.top + r.height/2);
                if (hit && a.contains(hit)) { a.click(); return true; }
            }
            return false;
            """#
        let activated = try await web.callAsyncJavaScript(activate, arguments: ["target": child.absoluteString], in: nil, contentWorld: .defaultClient)
        guard activated as? Bool == true else { return ["error": "페이지에서 해당 문서 링크를 열 수 없습니다."] }
        var page = try await snapshot(differentFrom: original)
        if page["url"] as? String == first["url"] as? String { page["url"] = child.absoluteString }
        return page
    }
}

@main
private struct ReaderCommand {
    @MainActor static func main() async {
        let args = CommandLine.arguments
        guard (2...4).contains(args.count), let url = URL(string: args[1]),
              ["http", "https"].contains(url.scheme), url.host != nil, url.user == nil, url.password == nil else { exit(2) }
        let discover = args.count == 3 && args[2] == "--links"
        let child = args.count == 4 && args[2] == "--visit" ? URL(string: args[3]) : nil
        guard args.count == 2 || discover || child != nil else { exit(2) }
        NSApplication.shared.setActivationPolicy(.prohibited)
        do {
            let page = try await PageReader().read(url, discover: discover, child: child)
            FileHandle.standardOutput.write(try JSONSerialization.data(withJSONObject: page))
            exit(page["error"] == nil ? 0 : 1)
        } catch {
            FileHandle.standardError.write(Data(error.localizedDescription.utf8))
            exit(1)
        }
    }
}
