import SwiftUI
import WebKit

struct ChatView: NSViewRepresentable {
    let url: URL
    let reloadID: Int
    @Binding var error: String?
    let session: AGXSession

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandlerWithReply, WKScriptMessageHandler {
        var owner: ChatView
        var loadedID: Int?
        var preparation: Task<Void, Never>?
        var urlObservation: NSKeyValueObservation?
        var draft = ""
        var armedAt = Date.distantPast
        var reads: [String: Task<Void, Never>] = [:]
        var chatRuns: [UUID: UUID] = [:]

        init(_ owner: ChatView) { self.owner = owner }

        func rememberLocation(_ web: WKWebView) {
            guard let location = web.url, location.scheme == owner.url.scheme, location.host == owner.url.host,
                  location.port == owner.url.port, owner.session.sessions.chatPort == location.port else { return }
            let fragment = (location.fragment ?? "").components(separatedBy: "?")[0]
            if fragment.isEmpty || fragment == "/" {
                owner.session.sessions.chatPath = "/"
            } else if fragment.range(of: #"^/chat/[A-Za-z0-9_-]+$"#, options: .regularExpression) != nil {
                owner.session.sessions.chatPath = fragment
            }
        }

        func isChat(_ message: WKScriptMessage) -> Bool {
            let origin = message.frameInfo.securityOrigin
            return message.frameInfo.isMainFrame && origin.protocol == owner.url.scheme &&
                origin.host == owner.url.host && origin.port == owner.url.port
        }

        // The isolated script records only the text present in the user's composer.
        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            guard isChat(message) else { return }
            if message.name == "agxUsage", let event = message.body as? [String: String],
               let key = event["id"].flatMap(UUID.init(uuidString:)), let state = event["state"] {
                if state == "start", chatRuns[key] == nil, owner.session.connection == .ready {
                    chatRuns[key] = owner.session.beginUsage(.chat)
                } else if let id = chatRuns[key], let status = ["done": UsageStatus.completed, "failed": .failed, "cancelled": .cancelled][state] {
                    chatRuns[key] = nil
                    owner.session.usage.finish(id, status)
                }
                return
            }
            guard message.name == "agxDraft", let text = message.body as? String else { return }
            draft = text.trimmingCharacters(in: .whitespacesAndNewlines)
            armedAt = Date()
        }

        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage,
                                   replyHandler: @escaping (Any?, String?) -> Void) {
            guard isChat(message), let args = message.body as? [String: String] else {
                replyHandler(nil, "채팅 요청을 확인할 수 없습니다."); return
            }
            if let id = args["cancel"] {
                reads[id]?.cancel()
                replyHandler(NSNull(), nil); return
            }
            guard let id = args["id"], let text = args["text"], !draft.isEmpty,
                  Date().timeIntervalSince(armedAt) < 90, text.contains(draft) else {
                replyHandler(NSNull(), nil); return
            }
            let prompt = draft
            draft = ""
            reads[id] = Task {
                defer { reads[id] = nil }
                do {
                    guard let script = Bundle.main.url(forResource: "agx-search", withExtension: "py") else {
                        throw CocoaError(.fileNoSuchFile)
                    }
                    try Task.checkCancellation()
                    let child = try Child("/usr/bin/python3", ["-u", script.path, prompt],
                                          environment: ["AGX_SEARCH_OUTPUT": "chat-links", "PYTHONIOENCODING": "utf-8"])
                    defer { child.stop() }
                    var context: String?
                    var failure = "페이지 본문을 읽지 못했습니다."
                    for await line in child.lines {
                        if let fields = try? JSONDecoder().decode([String: String].self, from: Data(line.utf8)) {
                            context = fields["context"]
                            if let error = fields["error"] { failure = error }
                        }
                    }
                    try Task.checkCancellation()
                    if let context, child.process.terminationStatus == 0 { replyHandler(context, nil) }
                    else { replyHandler(nil, failure) }
                } catch { replyHandler(nil, error.localizedDescription) }
            }
        }

        func reset() {
            draft = ""
            for task in reads.values { task.cancel() }
            for id in chatRuns.values { owner.session.usage.finish(id, .cancelled) }
            chatRuns.removeAll()
        }

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) { reset() }

        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let target = action.request.url else { decisionHandler(.cancel); return }
            let local = target.scheme == owner.url.scheme && target.host == owner.url.host && target.port == owner.url.port
            if local {
                if action.targetFrame == nil {
                    webView.load(action.request)
                    decisionHandler(.cancel)
                } else {
                    decisionHandler(.allow)
                }
            } else {
                if action.navigationType == .linkActivated && ["https", "http"].contains(target.scheme) {
                    NSWorkspace.shared.open(target)
                }
                decisionHandler(.cancel)
            }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { owner.error = nil }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            if (error as NSError).code != NSURLErrorCancelled { owner.error = error.localizedDescription }
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            if (error as NSError).code != NSURLErrorCancelled { owner.error = error.localizedDescription }
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            reset()
            owner.error = "채팅 화면이 종료되었습니다."
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        let controller = config.userContentController
        let capture = #"""
        (() => {
            const remember = event => {
                if (!event.isTrusted) return;
                const form = event.target.closest?.("form");
                if (!form) return;
                const editor = form.querySelector('[contenteditable="true"],textarea');
                const text = editor?.value ?? editor?.innerText ?? "";
                window.webkit.messageHandlers.agxDraft.postMessage(/https?:\/\//i.test(text) ? text : "");
            };
            window.addEventListener("submit", remember, true);
            window.addEventListener("keydown", e => { if (e.key === "Enter" && !e.isComposing) remember(e); }, true);
        })()
        """#
        controller.add(context.coordinator, contentWorld: .defaultClient, name: "agxDraft")
        controller.add(context.coordinator, contentWorld: .page, name: "agxUsage")
        controller.addScriptMessageHandler(context.coordinator, contentWorld: .page, name: "agxChatLinks")
        controller.addUserScript(WKUserScript(source: capture, injectionTime: .atDocumentStart,
                                              forMainFrameOnly: true, in: .defaultClient))
        if let file = Bundle.main.url(forResource: "chat-drafts", withExtension: "js"),
           let script = try? String(contentsOf: file, encoding: .utf8) {
            controller.addUserScript(WKUserScript(source: script, injectionTime: .atDocumentEnd,
                                                  forMainFrameOnly: true, in: .page))
        }
        if let scriptURL = Bundle.main.url(forResource: "chat-links", withExtension: "js"),
           let script = try? String(contentsOf: scriptURL, encoding: .utf8) {
            controller.addUserScript(WKUserScript(source: script, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        }
        let web = WKWebView(frame: .zero, configuration: config)
        web.navigationDelegate = context.coordinator
        let coordinator = context.coordinator
        coordinator.urlObservation = web.observe(\.url, options: [.new]) { [weak coordinator, weak web] _, _ in
            Task { @MainActor in
                guard let coordinator, coordinator.urlObservation != nil, let web else { return }
                coordinator.rememberLocation(web)
            }
        }
        return web
    }

    static func dismantleNSView(_ web: WKWebView, coordinator: Coordinator) {
        coordinator.preparation?.cancel()
        coordinator.urlObservation?.invalidate()
        coordinator.urlObservation = nil
        coordinator.rememberLocation(web)
        coordinator.reset()
        web.configuration.userContentController.removeAllScriptMessageHandlers()
    }

    func updateNSView(_ web: WKWebView, context: Context) {
        context.coordinator.owner = self
        guard context.coordinator.loadedID != reloadID else { return }
        context.coordinator.reset()
        context.coordinator.loadedID = reloadID
        context.coordinator.preparation?.cancel()
        context.coordinator.preparation = Task { @MainActor in
            do {
                guard let port = url.port else { throw URLError(.badURL) }
                try await ChatStorage.prepare(port: port, sessions: session.sessions, store: web.configuration.websiteDataStore)
                try Task.checkCancellation()
                var destination = URLComponents(url: url, resolvingAgainstBaseURL: false)!
                destination.fragment = session.sessions.chatPath
                var request = URLRequest(url: destination.url!)
                request.setValue("text/html", forHTTPHeaderField: "Accept")
                request.setValue("gzip", forHTTPHeaderField: "Accept-Encoding")
                web.load(request)
            } catch {
                if !Task.isCancelled { self.error = "대화 복원 실패 · " + error.localizedDescription }
            }
        }
    }
}
