import Foundation

struct SearchDraft: Codable {
    var question = ""
    var query = ""
    var includeLinkedPages = true
    var maxAnswerTokens = "2000"
    var resultID: UUID?
}

struct SavedSummary: Codable, Identifiable {
    let id: UUID
    let date: Date
    let draft: SearchDraft
    let answer: String
    let sources: [Source]
    let coverage: String
}

struct SummaryEntry: Decodable, Identifiable {
    let id: UUID
    let date: Date
    let draft: SearchDraft
    var title: String { draft.question.isEmpty ? draft.query : draft.question }
}

@MainActor
final class SavedSessions: ObservableObject {
    static let ports = [8080, 18080, 18081, 18082]
    let defaults: UserDefaults
    let directory: URL
    @Published private(set) var summaries: [SummaryEntry] = []
    @Published var issue = ""

    init(directory: URL? = nil, defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.directory = directory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("AGX LLM/Sessions", isDirectory: true)
        do {
            let files = try FileManager.default.contentsOfDirectory(at: self.directory, includingPropertiesForKeys: nil)
            for file in files where UUID(uuidString: file.deletingPathExtension().lastPathComponent) != nil && file.pathExtension == "json" {
                do { summaries.append(try JSONDecoder().decode(SummaryEntry.self, from: Data(contentsOf: file))) }
                catch { issue = "저장된 요약을 읽지 못했습니다. " + error.localizedDescription }
            }
            summaries.sort { $0.date > $1.date }
        } catch let error as NSError where error.domain == NSCocoaErrorDomain && error.code == NSFileReadNoSuchFileError {
            // Created on the first saved summary.
        } catch { issue = error.localizedDescription }
    }

    var draft: SearchDraft? {
        get {
            guard let data = defaults.data(forKey: "session.searchDraft") else { return nil }
            return try? JSONDecoder().decode(SearchDraft.self, from: data)
        }
        set {
            if let value = newValue, let data = try? JSONEncoder().encode(value) { defaults.set(data, forKey: "session.searchDraft") }
        }
    }

    var chatPort: Int? {
        get {
            let port = defaults.integer(forKey: "session.chatPort")
            return Self.ports.contains(port) ? port : nil
        }
        set { defaults.set(newValue, forKey: "session.chatPort") }
    }

    var chatPath: String {
        get { defaults.string(forKey: "session.chatPath") ?? "/" }
        set { defaults.set(newValue, forKey: "session.chatPath") }
    }

    private func file(_ id: UUID) -> URL { directory.appendingPathComponent(id.uuidString).appendingPathExtension("json") }

    func save(_ summary: SavedSummary) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                               attributes: [.posixPermissions: 0o700])
        try JSONEncoder().encode(summary).write(to: file(summary.id), options: .atomic)
        summaries.insert(SummaryEntry(id: summary.id, date: summary.date, draft: summary.draft), at: 0)
    }

    func read(_ id: UUID) throws -> SavedSummary {
        try JSONDecoder().decode(SavedSummary.self, from: Data(contentsOf: file(id)))
    }

    func remove(_ id: UUID) throws {
        try FileManager.default.removeItem(at: file(id))
        summaries.removeAll { $0.id == id }
    }
}
