import Combine
import Foundation

enum Route: String, CaseIterable {
    case tailscale = "Tailscale", usb = "USB"

    var host: String {
        self == .tailscale ? "agx" : "192.168.55.1"
    }
}

enum Connection: Equatable {
    case offline, connecting, checking, loading, needsServer, ready, failed

    var title: String {
        switch self {
        case .offline: return "연결 안 됨"
        case .connecting: return "SSH 연결 중"
        case .checking: return "서버 확인 중"
        case .loading: return "모델 준비 중"
        case .needsServer: return "서버 시작 필요"
        case .ready: return "연결됨"
        case .failed: return "연결 실패"
        }
    }
}

struct Source: Codable {
    let title: String
    let url: String
    let excerpt: String?
}

private struct SearchEvent: Decodable {
    var progress: String?
    var error: String?
    var answer: String?
    var sources: [Source]?
    var coverage: String?
}

private struct JobError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

// Keep stdin open for the SSH session. EOF also releases the tunnel if the app exits.
final class Child {
    let process = Process()
    let lines: AsyncStream<String>
    private let input = Pipe()

    init(_ path: String, _ arguments: [String], environment: [String: String] = [:]) throws {
        let output = Pipe()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        process.standardInput = input
        process.standardOutput = output
        process.standardError = output
        process.environment = ProcessInfo.processInfo.environment.merging(environment) { _, new in new }
        let (lines, writer) = AsyncStream<String>.makeStream()
        self.lines = lines
        try process.run()
        let process = self.process
        DispatchQueue.global(qos: .utility).async {
            let handle = output.fileHandleForReading
            var buffer = Data()
            while true {
                let bytes = handle.availableData
                if bytes.isEmpty { break }
                buffer.append(bytes)
                while let end = buffer.firstIndex(of: 10) {
                    writer.yield(String(decoding: buffer[..<end], as: UTF8.self))
                    buffer.removeSubrange(...end)
                }
            }
            if !buffer.isEmpty { writer.yield(String(decoding: buffer, as: UTF8.self)) }
            process.waitUntilExit()
            writer.finish()
        }
    }

    func stop() {
        try? input.fileHandleForWriting.close()
        if process.isRunning { process.terminate() }
    }
}

@MainActor
final class AGXSession: ObservableObject {
    let usage: UsageHistory
    let sessions: SavedSessions
    private var restoringDraft = false
    @Published private(set) var summaryID: UUID?
    private var searchUsageID: UUID?

    init(usage: UsageHistory? = nil, sessions: SavedSessions? = nil) {
        self.usage = usage ?? UsageHistory()
        self.sessions = sessions ?? SavedSessions()
        route = self.sessions.defaults.string(forKey: "session.route").flatMap(Route.init(rawValue:)) ?? .tailscale
        if let draft = self.sessions.draft {
            if let id = draft.resultID { openSummary(id) }
            restoreFields(draft)
            if let override = ProcessInfo.processInfo.environment["AGX_MAX_TOKENS"] { maxAnswerTokens = override }
            saveDraft()
        }
    }

    func beginUsage(_ kind: UsageKind) -> UUID {
        usage.begin(kind, route: route, sshOptions: sshOptions)
    }
    @Published var route: Route = .tailscale {
        didSet { sessions.defaults.set(route.rawValue, forKey: "session.route") }
    }
    @Published private(set) var connection: Connection = .offline
    @Published private(set) var detail = ""
    @Published private(set) var baseURL: URL?
    @Published private(set) var starting = false

    @Published var question = "" { didSet { saveDraft() } }
    @Published var query = "" { didSet { saveDraft() } }
    @Published var includeLinkedPages = true { didSet { saveDraft() } }
    @Published var maxAnswerTokens = ProcessInfo.processInfo.environment["AGX_MAX_TOKENS"] ?? "2000" { didSet { saveDraft() } }
    @Published private(set) var searching = false
    @Published private(set) var searchProgress = ""
    @Published private(set) var searchError = ""
    @Published private(set) var answer = ""
    @Published private(set) var sources: [Source] = []
    @Published private(set) var coverage = ""

    private var tunnel: Child?
    private var launcher: Child?
    private var search: Child?
    private var connectionTask: Task<Void, Never>?
    private var healthTask: Task<Void, Never>?
    private var launchTask: Task<Void, Never>?
    private var searchTask: Task<Void, Never>?
    private let http = URLSession(configuration: .ephemeral)

    private var sshOptions: [String] {
        ["-T", "-o", "BatchMode=yes", "-o", "StrictHostKeyChecking=yes",
         "-o", "HostKeyAlias=agx.local", "-o", "ControlPath=none",
         "-o", "ConnectTimeout=8", "-o", "ServerAliveInterval=10",
         "-o", "ServerAliveCountMax=2"]
    }

    func connect() {
        disconnect()
        connection = .connecting
        let host = "subin@" + route.host
        connectionTask = Task {
            do {
                // ExitOnForwardFailure prevents us from using another app's listener.
                let preferred = sessions.chatPort ?? 8080
                for port in [preferred] + SavedSessions.ports.filter({ $0 != preferred }) {
                    try Task.checkCancellation()
                    let forward = "127.0.0.1:\(port):127.0.0.1:8080"
                    let child = try Child("/usr/bin/ssh", sshOptions + [
                        "-o", "ExitOnForwardFailure=yes", "-L", forward, host,
                        "echo AGX_TUNNEL_READY && exec cat >/dev/null"
                    ], environment: ["LC_ALL": "C"])
                    tunnel = child
                    var diagnostic = ""
                    var addressInUse = false
                    var bound = false
                    for await line in child.lines {
                        try Task.checkCancellation()
                        if line == "AGX_TUNNEL_READY" && !bound {
                            bound = true
                            let url = URL(string: "http://127.0.0.1:\(port)")!
                            baseURL = url
                            connection = .checking
                            monitor(url)
                        } else {
                            if line.contains("Address already in use") { addressInUse = true }
                            diagnostic = String((diagnostic + "\n" + line).suffix(1400))
                        }
                    }
                    try Task.checkCancellation()
                    if !bound && addressInUse { continue }
                    let raw = diagnostic.trimmingCharacters(in: .whitespacesAndNewlines)
                    throw JobError(message: raw.isEmpty ? "SSH 연결이 종료되었습니다." : raw)
                }
                throw JobError(message: "맥의 로컬 포트 8080과 18080~18082가 모두 사용 중입니다.")
            } catch {
                guard !Task.isCancelled else { return }
                disconnect()
                connection = .failed
                detail = error.localizedDescription
            }
        }
    }

    private func monitor(_ url: URL) {
        healthTask = Task {
            while !Task.isCancelled {
                var request = URLRequest(url: url.appendingPathComponent("health"))
                request.timeoutInterval = 3
                var next = Connection.needsServer
                do {
                    let (data, response) = try await http.data(for: request)
                    let status = (response as? HTTPURLResponse)?.statusCode
                    let body = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
                    if status == 200 && body?["status"] as? String == "ok" { next = .ready }
                    if status == 503 { next = .loading }
                } catch {}
                guard !Task.isCancelled else { return }
                if !starting || next == .ready {
                    connection = next
                    if next == .ready { detail = "" }
                }
                try? await Task.sleep(for: .seconds(next == .ready ? 8 : 2))
            }
        }
    }

    func startServer() {
        guard connection == .needsServer, !starting else { return }
        starting = true
        connection = .loading
        detail = ""
        let host = "subin@" + route.host
        launchTask = Task {
            defer { if !Task.isCancelled { starting = false; launcher = nil } }
            do {
                guard let script = Bundle.main.url(forResource: "start-server", withExtension: "sh") else {
                    throw JobError(message: "서버 시작 스크립트를 찾을 수 없습니다.")
                }
                let command = try String(contentsOf: script, encoding: .utf8)
                try Task.checkCancellation()
                let child = try Child("/usr/bin/ssh", sshOptions + [host, command])
                launcher = child
                var log = ""
                for await line in child.lines {
                    if Task.isCancelled { return }
                    if line == "AGX에서 5분 유휴 종료 기능을 준비하는 중…" { detail = line }
                    log = String((log + "\n" + line).suffix(1600))
                }
                try Task.checkCancellation()
                if child.process.terminationStatus != 0 {
                    throw JobError(message: log.trimmingCharacters(in: .whitespacesAndNewlines))
                }
            } catch {
                guard !Task.isCancelled else { return }
                connection = .needsServer
                detail = error.localizedDescription
            }
        }
    }

    func disconnect() {
        connectionTask?.cancel()
        healthTask?.cancel()
        launchTask?.cancel()
        launcher?.stop()
        launcher = nil
        tunnel?.stop()
        tunnel = nil
        starting = false
        baseURL = nil
        connection = .offline
        detail = ""
        if searching { cancelSearch(message: "연결이 끊겨 검색을 중단했습니다.") }
        usage.finishAll(.cancelled)
    }

    private var currentDraft: SearchDraft {
        SearchDraft(question: question, query: query, includeLinkedPages: includeLinkedPages,
                    maxAnswerTokens: maxAnswerTokens, resultID: summaryID)
    }

    private func saveDraft() {
        if !restoringDraft { sessions.draft = currentDraft }
    }

    private func restoreFields(_ draft: SearchDraft) {
        restoringDraft = true
        question = draft.question
        query = draft.query
        includeLinkedPages = draft.includeLinkedPages
        maxAnswerTokens = draft.maxAnswerTokens
        restoringDraft = false
    }

    func openSummary(_ id: UUID) {
        guard !searching else { return }
        do {
            let result = try sessions.read(id)
            restoreFields(result.draft)
            summaryID = id
            answer = result.answer
            sources = result.sources
            coverage = result.coverage
            searchError = ""
            saveDraft()
        } catch { sessions.issue = "요약을 열지 못했습니다. " + error.localizedDescription }
    }

    func newSummary() {
        guard !searching else { return }
        summaryID = nil
        restoreFields(SearchDraft(includeLinkedPages: includeLinkedPages, maxAnswerTokens: maxAnswerTokens))
        answer = ""
        sources = []
        coverage = ""
        searchError = ""
        saveDraft()
    }

    func runSearch() {
        let prompt = question.trimmingCharacters(in: .whitespacesAndNewlines)
        let keywords = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard connection == .ready, let baseURL, !searching, canSummarize, let tokenLimit else { return }
        searching = true
        summaryID = nil
        saveDraft()
        let submitted = currentDraft
        answer = ""
        sources = []
        coverage = ""
        searchError = ""
        searchProgress = hasPageURL ? "보낸 URL에서 본문을 읽는 중…" : "웹에서 자료를 찾는 중…"
        let run = beginUsage(hasPageURL ? .url : .search)
        searchUsageID = run
        searchTask = Task {
            defer {
                if !Task.isCancelled {
                    usage.finish(run, searchError.isEmpty ? .completed : .failed)
                    searchUsageID = nil
                    searching = false
                    search = nil
                }
            }
            do {
                guard let script = Bundle.main.url(forResource: "agx-search", withExtension: "py") else {
                    throw JobError(message: "검색 스크립트를 찾을 수 없습니다.")
                }
                try Task.checkCancellation()
                let child = try Child("/usr/bin/python3", ["-u", script.path, prompt.isEmpty ? "이 페이지의 핵심 내용을 요약해 줘." : prompt, keywords.isEmpty ? prompt : keywords],
                                      environment: ["AGX_LLM_BASE_URL": baseURL.absoluteString,
                                                    "AGX_MAX_TOKENS": String(tokenLimit),
                                                    "AGX_FOLLOW_LINKS": includeLinkedPages ? "1" : "0",
                                                    "AGX_SEARCH_OUTPUT": "jsonl", "PYTHONIOENCODING": "utf-8"])
                search = child
                var diagnostic = ""
                for await line in child.lines {
                    try Task.checkCancellation()
                    guard let event = try? JSONDecoder().decode(SearchEvent.self, from: Data(line.utf8)) else {
                        diagnostic = String((diagnostic + "\n" + line).suffix(900))
                        continue
                    }
                    if let progress = event.progress { searchProgress = progress }
                    if let error = event.error { diagnostic = error }
                    if let text = event.answer {
                        answer = text
                        sources = event.sources ?? []
                        coverage = event.coverage ?? ""
                    }
                }
                try Task.checkCancellation()
                if child.process.terminationStatus != 0 || answer.isEmpty {
                    throw JobError(message: diagnostic.isEmpty ? "검색 결과를 받지 못했습니다." : diagnostic)
                }
                let result = SavedSummary(id: UUID(), date: Date(), draft: submitted, answer: answer, sources: sources, coverage: coverage)
                do {
                    try sessions.save(result)
                    summaryID = result.id
                    saveDraft()
                } catch { sessions.issue = "요약을 저장하지 못했습니다. " + error.localizedDescription }
            } catch {
                guard !Task.isCancelled else { return }
                searchError = error.localizedDescription
            }
        }
    }

    var canSummarize: Bool {
        !question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || hasPageURL
    }

    var tokenLimit: Int? {
        let input = maxAnswerTokens.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let value = Int(input), value > 0 else { return nil }
        return value
    }

    var hasPageURL: Bool {
        (question + "\n" + query).range(of: #"https?://"#, options: [.regularExpression, .caseInsensitive]) != nil
    }

    func cancelSearch(message: String = "검색을 중단했습니다.") {
        searchTask?.cancel()
        search?.stop()
        if let id = searchUsageID { usage.finish(id, .cancelled) }
        searchUsageID = nil
        search = nil
        searching = false
        searchError = message
    }
}
