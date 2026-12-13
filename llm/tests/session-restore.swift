import AppKit
import WebKit

struct CheckError: Error { let message: String }
@main struct StorageCheck {
    @MainActor static func main() async {
        let store = WKWebsiteDataStore.nonPersistent()
        let suite = "session-migration-check." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        defer { try? FileManager.default.removeItem(at: directory); defaults.removePersistentDomain(forName: suite) }
        let archive = SavedSessions(directory:directory, defaults:defaults)
        func run(_ port: Int, _ js: String) async throws -> Any? {
            let config = WKWebViewConfiguration()
            config.websiteDataStore = store
            let web = WKWebView(frame:.zero,configuration:config)
            web.loadHTMLString("<p>test</p>",baseURL:URL(string:"http://127.0.0.1:\(port)/")!)
            for _ in 0..<100 {
                try await Task.sleep(for:.milliseconds(30))
                if !web.isLoading && web.url?.port == port { break }
            }
            return try await web.callAsyncJavaScript(js,arguments:[:],in:nil,contentWorld:.defaultClient)
        }
        let open = """
        const req = r => new Promise((ok,fail)=>{r.onsuccess=()=>ok(r.result);r.onerror=()=>fail(r.error)});
        const op = indexedDB.open('LlamaUi',20);
        op.onupgradeneeded=()=>{for(const n of ['conversations','messages','groups']){
            const t=op.result.createObjectStore(n,{keyPath:'id'});if(n==='messages')t.createIndex('convId','convId');}};
        const db=await req(op);
        """
        do {
            _ = try await run(8080,open + """
            const tx=db.transaction(['conversations','messages','groups'],'readwrite');
            tx.objectStore('conversations').put({id:'chat-a',name:'원래 대화',lastModified:100,currNode:'msg-a'});
            tx.objectStore('messages').put({id:'msg-a',convId:'chat-a',extra:[{content:'첨부 본문'}],content:'질문'});
            tx.objectStore('groups').put({id:'grp',updatedAt:5,name:'그룹'});
            localStorage.setItem('agx.chat.draft.v1.chat-a','입력 중');
            localStorage.setItem('private-test-key','stay here');
            await new Promise((ok,fail)=>{ tx.oncomplete=ok;tx.onabort=fail; }); db.close(); return true;
            """)
            _ = try await run(18080,open + """
            const tx=db.transaction('conversations','readwrite');tx.objectStore('conversations').put({id:'local',lastModified:7});
            await new Promise(ok=>tx.oncomplete=ok);db.close();return true;
            """)
            try await ChatStorage.prepare(port: 18080, sessions: archive, store: store)
            let info = try await run(18080,open + """
            const tx=db.transaction(['conversations','messages','groups']);
            const [chats,message,groups]=await Promise.all([req(tx.objectStore('conversations').count()),req(tx.objectStore('messages').get('msg-a')),req(tx.objectStore('groups').count())]);
            db.close();return chats===2 && groups===1 && message.extra[0].content==='첨부 본문' && localStorage.getItem('agx.chat.draft.v1.chat-a')==='입력 중' && localStorage.getItem('private-test-key')===null;
            """)
            guard info as? Bool == true else { throw CheckError(message:"migration lost data") }
            _ = try await run(18080,open + """
            const tx=db.transaction(['conversations','messages'],'readwrite');tx.objectStore('conversations').delete('chat-a');tx.objectStore('messages').delete('msg-a');
            await new Promise(ok=>tx.oncomplete=ok);db.close();return true;
            """)
            try await ChatStorage.prepare(port: 8080, sessions: archive, store: store)
            let back = try await run(8080,open + """
            const tx=db.transaction(['conversations','messages']);const [all,msg]=await Promise.all([req(tx.objectStore('conversations').getAllKeys()), req(tx.objectStore('messages').count())]); db.close();return all.join(',')==='local' && msg===0;
            """)
            guard back as? Bool == true else { throw CheckError(message:"deleted chat resurrected") }
            let draft = SearchDraft(question:"테스트 질문",query:"자료",includeLinkedPages:false,maxAnswerTokens:"700")
            let result = SavedSummary(id:UUID(),date:Date(),draft:draft,answer:"저장된 결과",
                sources:[Source(title:"자료",url:"https://example.org",excerpt:"발췌문")],coverage:"하위 문서 1개")
            try archive.save(result)
            let model = AGXSession(usage:UsageHistory(directory:directory.appendingPathComponent("usage")),sessions:archive)
            model.openSummary(result.id)
            model.question="편집 중인 질문"
            let reopened = AGXSession(usage:model.usage,sessions:SavedSessions(directory:directory,defaults:defaults))
            guard reopened.answer==result.answer, reopened.question=="편집 중인 질문", reopened.sources.first?.excerpt=="발췌문", reopened.tokenLimit==700 else { throw CheckError(message:"summary restore failed") }
            reopened.newSummary()
            guard reopened.answer.isEmpty && archive.summaries.count==1 else { throw CheckError(message:"new summary cleared an archive") }
            print("WebKit 포트 간 대화·첨부·그룹·초안 이동, 기존 기록 병합 및 삭제 유지, 검색 작업 복원 통과")
        } catch { print("FAIL", error);exit(1) }
    }
}
