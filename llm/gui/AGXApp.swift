import SwiftUI

// Use the property wrapper supplied by the macOS Command Line Tools.
private typealias ViewState<Value> = SwiftUI.State<Value>

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let session = AGXSession()
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func applicationWillTerminate(_ notification: Notification) { session.disconnect() }
}

@main
struct AGXApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate

    var body: some Scene {
        Window("AGX LLM", id: "main") {
            Workspace(session: delegate.session)
                .frame(minWidth: 840, minHeight: 570)
                .tint(.agxAccent)
        }
        .defaultSize(width: 1120, height: 750)
        .windowResizability(.contentMinSize)
    }
}

private extension Color {
    static let agxAccent = Color(nsColor: .systemTeal)
}

private enum Tab: String, CaseIterable {
    case chat = "채팅", search = "검색·요약", usage = "사용 기록"
    var icon: String {
        switch self {
        case .chat: return "bubble.left.and.bubble.right"
        case .search: return "doc.text.magnifyingglass"
        case .usage: return "chart.xyaxis.line"
        }
    }
}

private struct Workspace: View {
    @ObservedObject var session: AGXSession
    @AppStorage("session.lastTab") private var tab = Tab.chat
    @ViewState private var reloadID = 0
    @ViewState private var webError: String?
    @ViewState private var copied = false

    private var active: Bool { session.connection != .offline && session.connection != .failed }

    var body: some View {
        HStack(spacing: 0) {
            sidebar.frame(width: 216)
            Divider()
            VStack(spacing: 0) {
                HStack {
                    Text(tab.rawValue).font(.title2.bold())
                    if tab == .chat && session.connection == .ready {
                        Text("URL을 보내면 페이지 본문을 읽습니다.").font(.callout).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if tab == .chat, session.connection == .ready {
                        Button { reloadChat() } label: { Image(systemName: "arrow.clockwise") }
                            .help("채팅 화면 새로고침").accessibilityLabel("채팅 화면 새로고침")
                    }
                    if let url = session.baseURL, session.connection == .ready {
                        Menu {
                            Button("API 주소 복사") {
                                copyText(url.appendingPathComponent("v1").absoluteString)
                                copied = true
                            }
                            Button("브라우저에서 채팅 열기") { NSWorkspace.shared.open(url) }
                        } label: {
                            Label(copied ? "API 주소 복사됨" : "연결 도구", systemImage: copied ? "checkmark" : "ellipsis.circle")
                        }.fixedSize()
                    }
                }
                .buttonStyle(.borderless)
                .padding(.horizontal, 24).frame(height: 62)
                Divider()
                ZStack {
                    if session.connection == .ready, let url = session.baseURL {
                        ChatView(url: url, reloadID: reloadID, error: $webError, session: session)
                            .id(url)
                            .opacity(tab == .chat ? 1 : 0)
                            .allowsHitTesting(tab == .chat)
                            .accessibilityHidden(tab != .chat)
                        if let webError, tab == .chat {
                            VStack(spacing: 12) {
                                Text("채팅 화면을 열 수 없습니다").font(.headline)
                                Text(webError).foregroundStyle(.secondary)
                                Button("다시 열기") { reloadChat() }
                            }.frame(maxWidth: .infinity, maxHeight: .infinity)
                             .background(Color(nsColor: .windowBackgroundColor))
                        }
                    } else if tab == .chat {
                        connectionView
                    }
                    if tab == .search { SearchView(session: session, archive: session.sessions) }
                    if tab == .usage { UsageHistoryView(history: session.usage) }
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .onChange(of: session.baseURL) { _, _ in webError = nil; copied = false }
        .task(id: copied) {
            if copied {
                try? await Task.sleep(for: .seconds(2))
                if !Task.isCancelled { copied = false }
            }
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 11) {
                Image(systemName: "cpu").font(.system(size: 22, weight: .medium))
                    .foregroundStyle(.white).frame(width: 39, height: 39)
                    .background(LinearGradient(colors: [Color(red: 0.12, green: 0.48, blue: 0.53),
                                                        Color(red: 0.10, green: 0.31, blue: 0.41)],
                                               startPoint: .topLeading, endPoint: .bottomTrailing),
                                in: RoundedRectangle(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 2) {
                    Text("AGX LLM").font(.headline)
                    Text("Qwen3 · 14B").font(.caption).foregroundStyle(.secondary)
                }
            }.padding(.bottom, 32).padding(.horizontal, 6)
            ForEach(Tab.allCases, id: \.self) { item in
                Button { tab = item } label: {
                    Label(item.rawValue, systemImage: item.icon)
                        .font(.system(size: 14, weight: item == tab ? .semibold : .regular))
                        .padding(.horizontal, 12).frame(maxWidth: .infinity, alignment: .leading)
                        .frame(height: 37).contentShape(Rectangle())
                        .background(item == tab ? Color.agxAccent.opacity(0.16) : .clear,
                                    in: RoundedRectangle(cornerRadius: 7))
                }.buttonStyle(.plain).padding(.bottom, 3)
            }
            Spacer()
            Divider().padding(.bottom, 14)
            HStack {
                Circle().fill(session.connection == .ready ? Color.green : active ? .orange : .secondary).frame(width: 7, height: 7)
                Text(session.connection.title).font(.callout.weight(.medium))
                Spacer()
            }
            Picker("연결 방식", selection: $session.route) {
                ForEach(Route.allCases, id: \.self) { route in Text(route.rawValue).tag(route) }
            }.pickerStyle(.segmented).labelsHidden().disabled(active).padding(.top, 12)
            Text(session.route.host).font(.system(.caption, design: .monospaced))
                .foregroundStyle(.secondary).padding(.vertical, 8)
            Button {
                if active { session.disconnect() } else { session.connect() }
            } label: {
                Label(active ? "연결 해제" : "AGX 연결", systemImage: active ? "xmark.circle" : "cable.connector")
                    .frame(maxWidth: .infinity)
            }.controlSize(.large)
            if session.connection == .needsServer {
                Button("서버 시작") { session.startServer() }
                    .buttonStyle(.borderedProminent).frame(maxWidth: .infinity).padding(.top, 8)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 22)
        .background(Color(nsColor: .controlBackgroundColor))
    }

    private var connectionView: some View {
        let state = session.connection
        return VStack(spacing: 14) {
            if [.connecting, .checking, .loading].contains(state) {
                ProgressView().controlSize(.regular)
            } else {
                Image(systemName: state == .failed ? "exclamationmark.circle" : "bubble.left.and.bubble.right")
                    .font(.system(size: 36, weight: .light)).foregroundStyle(Color.agxAccent)
            }
            Text(state == .offline ? "AGX에서 대화 시작하기" : state.title)
                .font(.title2.weight(.semibold))
            Text(connectionHint).foregroundStyle(.secondary).multilineTextAlignment(.center)
            if !session.detail.isEmpty {
                ScrollView { Text(session.detail).font(.system(.caption, design: .monospaced)).textSelection(.enabled) }
                    .frame(maxHeight: 72)
            }
        }.frame(maxWidth: 450).padding(26)
    }

    private var connectionHint: String {
        switch session.connection {
        case .offline: return "사이드바에서 연결 방식을 선택하고 ‘AGX 연결’을 누르세요."
        case .connecting: return "\(session.route.rawValue)로 AGX에 SSH 터널을 여는 중입니다."
        case .checking: return "AGX의 llama.cpp 서버 상태를 확인하고 있습니다."
        case .loading: return "모델이 준비되면 채팅 화면이 열립니다."
        case .needsServer: return "‘서버 시작’을 누르면 Qwen3를 실행합니다. 마지막 모델 요청이 끝나고 5분이 지나면 자동 종료됩니다."
        case .failed: return "AGX 전원과 네트워크, 맥의 SSH 키 설정을 확인한 뒤 다시 연결하세요."
        case .ready: return ""
        }
    }

    private func reloadChat() { webError = nil; reloadID += 1 }
}

private func copyText(_ value: String) {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(value, forType: .string)
}

private struct SearchView: View {
    @ObservedObject var session: AGXSession
    @ObservedObject var archive: SavedSessions
    @ViewState private var expandedSource: String?
    @ViewState private var confirmDelete = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Menu {
                        ForEach(archive.summaries) { entry in
                            Button {
                                session.openSummary(entry.id)
                                expandedSource = nil
                            } label: {
                                let title = entry.title.replacingOccurrences(of: "\n", with: " ").prefix(54)
                                Text("\(entry.date.formatted(date: .abbreviated, time: .shortened)) · \(title)")
                            }
                        }
                    } label: {
                        Label("저장된 요약 (\(archive.summaries.count))", systemImage: "clock.arrow.circlepath")
                    }.fixedSize().disabled(archive.summaries.isEmpty)
                    Button("새 요약") { session.newSummary(); expandedSource = nil }
                    Spacer()
                    if session.summaryID != nil { Button("현재 요약 삭제…") { confirmDelete = true } }
                }.disabled(session.searching)
                if !archive.issue.isEmpty {
                    Text(archive.issue).foregroundStyle(.secondary).textSelection(.enabled)
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("질문").font(.headline)
                    TextField("질문이나 웹페이지 URL을 입력하세요", text: $session.question, axis: .vertical)
                        .lineLimit(2...6).textFieldStyle(.roundedBorder).disabled(session.searching)
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("검색어 또는 URL").font(.headline)
                    TextField("URL을 넣으면 해당 페이지를 읽습니다", text: $session.query)
                        .textFieldStyle(.roundedBorder).disabled(session.searching)
                    if session.hasPageURL {
                        Toggle("같은 사이트의 하위 문서도 읽기", isOn: $session.includeLinkedPages)
                            .disabled(session.searching)
                        Text(session.includeLinkedPages
                             ? "입력 URL 최대 3개와 목차·본문에 연결된 하위 문서 최대 4개에서 총 9,000자를 읽습니다."
                             : "입력 URL 최대 3개에서 총 9,000자를 읽습니다.")
                            .font(.caption).foregroundStyle(.secondary)
                    } else {
                        Text("검색 자료는 최대 3개까지, 자료마다 최대 3,000자를 읽습니다.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                HStack(spacing: 8) {
                    Text("최대 답변 길이").font(.headline)
                    TextField("2000", text: $session.maxAnswerTokens)
                        .accessibilityLabel("최대 답변 길이(토큰)")
                        .textFieldStyle(.roundedBorder).frame(width: 76).disabled(session.searching)
                    Text("토큰").foregroundStyle(.secondary)
                    if session.tokenLimit == nil {
                        Text("1 이상의 정수를 입력하세요.").font(.caption).foregroundStyle(.red)
                    }
                }
                HStack {
                    if session.searching {
                        ProgressView().controlSize(.small)
                        Text(session.searchProgress).font(.callout).foregroundStyle(.secondary).lineLimit(2)
                        Spacer()
                        Button("중단") { session.cancelSearch() }
                    } else {
                        if session.connection != .ready {
                            Text("AGX 연결 후 검색할 수 있습니다.").foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button(session.hasPageURL ? "URL 요약하기" : "검색하고 요약하기") { session.runSearch() }
                            .keyboardShortcut(.return, modifiers: .command)
                            .buttonStyle(.borderedProminent)
                            .disabled(session.connection != .ready || !session.canSummarize || session.tokenLimit == nil)
                    }
                }
                if !session.searchError.isEmpty {
                    Label(session.searchError, systemImage: "info.circle").textSelection(.enabled)
                }
                if !session.answer.isEmpty {
                    Divider().padding(.vertical, 5)
                    HStack {
                        Text("요약").font(.title3.bold())
                        Spacer()
                        Button("요약 복사") { copyText(session.answer) }
                    }
                    Text(session.answer).textSelection(.enabled).lineSpacing(5)
                    Text("출처").font(.headline).padding(.top, 4)
                    if !session.coverage.isEmpty {
                        Text(session.coverage).font(.caption).foregroundStyle(.secondary)
                    }
                    ForEach(Array(session.sources.enumerated()), id: \.offset) { index, source in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                if let url = URL(string: source.url), let scheme = url.scheme, ["https", "http"].contains(scheme) {
                                    Link("[\(index + 1)] \(source.title)", destination: url).help(source.url)
                                } else {
                                    Text("[\(index + 1)] \(source.title)").textSelection(.enabled)
                                }
                                Spacer()
                                if source.excerpt != nil {
                                    Button(expandedSource == source.url ? "발췌 닫기" : "발췌 보기") {
                                        expandedSource = expandedSource == source.url ? nil : source.url
                                    }.controlSize(.small)
                                }
                            }
                            if expandedSource == source.url, let excerpt = source.excerpt {
                                Text(excerpt).font(.callout).textSelection(.enabled).padding(.vertical, 4)
                            }
                        }
                    }
                }
            }.frame(maxWidth: 720, alignment: .leading).padding(30)
             .frame(maxWidth: .infinity)
        }.background(Color(nsColor: .windowBackgroundColor))
         .onChange(of: session.searching) { _, searching in if searching { expandedSource = nil } }
         .confirmationDialog("저장된 요약을 삭제할까요?", isPresented: $confirmDelete) {
             Button("삭제", role: .destructive) {
                 guard let id = session.summaryID else { return }
                 do { try archive.remove(id); session.newSummary() }
                 catch { archive.issue = "요약을 삭제하지 못했습니다. " + error.localizedDescription }
             }
         }
    }
}
