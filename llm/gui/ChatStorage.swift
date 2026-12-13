import WebKit

// Open only locally generated HTML. The old port may now belong to another service.
@MainActor
private final class StoragePage: NSObject, WKNavigationDelegate {
    let web: WKWebView
    private var loaded: CheckedContinuation<Void, Error>?

    init(store: WKWebsiteDataStore) {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = store
        web = WKWebView(frame: .zero, configuration: config)
        super.init()
        web.navigationDelegate = self
    }

    func open(port: Int) async throws {
        try Task.checkCancellation()
        try await withCheckedThrowingContinuation { continuation in
            loaded = continuation
            web.loadHTMLString("<!doctype html><title>AGX</title>", baseURL: URL(string: "http://127.0.0.1:\(port)/")!)
        }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        loaded?.resume(); loaded = nil
    }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        loaded?.resume(throwing: error); loaded = nil
    }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        loaded?.resume(throwing: error); loaded = nil
    }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        loaded?.resume(throwing: CocoaError(.xpcConnectionInterrupted)); loaded = nil
    }
}

@MainActor
enum ChatStorage {
    static func prepare(port: Int, sessions: SavedSessions, store: WKWebsiteDataStore) async throws {
        guard SavedSessions.ports.contains(port), sessions.chatPort != port else { return }
        guard let scriptURL = Bundle.main.url(forResource: "chat-storage", withExtension: "js") else { throw CocoaError(.fileNoSuchFile) }
        let script = try String(contentsOf: scriptURL, encoding: .utf8)
        let previous = sessions.chatPort
        let source = StoragePage(store: store)
        let target = StoragePage(store: store)
        try await target.open(port: port)
        // On upgrade, incorporate existing conversation histories from the app's supported ports.
        for old in previous.map({ [$0] }) ?? SavedSessions.ports.filter({ $0 != port }) {
            try await source.open(port: old)
            let data = try await source.web.callAsyncJavaScript(script, arguments: ["operation": "export"],
                                                                 in: nil, contentWorld: .defaultClient)
            try Task.checkCancellation()
            guard let snapshot = data as? String, !snapshot.isEmpty else { continue }
            _ = try await target.web.callAsyncJavaScript(script, arguments: ["operation": "import", "snapshot": snapshot, "initial": previous == nil],
                                                         in: nil, contentWorld: .defaultClient)
        }
        try Task.checkCancellation()
        sessions.chatPort = port
    }
}
