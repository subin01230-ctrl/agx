(() => {
    const prefix = "agx.chat.draft.v1.";
    function key() {
        const path = location.hash.slice(1).split("?")[0];
        if (!path || path === "/") return prefix + "new";
        return /^\/chat\/[A-Za-z0-9_-]+$/.test(path) ? prefix + path.slice(6) : null;
    }
    const selector = 'form .cm-content[contenteditable="true"],form textarea';
    function text(editor) {
        if (editor.tagName === "TEXTAREA") return editor.value;
        const doc = editor.cmTile?.view?.state?.doc;
        if (doc) return doc.toString(); // Includes lines outside CodeMirror's viewport.
        const copy = editor.cloneNode(true);
        for (const node of copy.querySelectorAll(".cm-placeholder,.cm-widgetBuffer")) node.remove();
        const lines = copy.querySelectorAll(".cm-line");
        return lines.length ? Array.from(lines, line => line.textContent).join("\n") : copy.textContent;
    }

    let bound, route, pending, timer, editorObserver;
    function save(id, value) {
        if (value) localStorage.setItem(id, value);
        else localStorage.removeItem(id);
    }
    function remember(event) {
        const editor = event.target.closest?.(selector);
        const id = key();
        if (!editor || !id) return;
        save(id, text(editor));
    }
    document.addEventListener("input", remember, true);

    function beforeSend(form) {
        const editor = form?.querySelector(selector);
        if (editor && key()) pending = {id: key(), value: text(editor)};
    }
    document.addEventListener("submit", e => beforeSend(e.target), true);
    document.addEventListener("keydown", e => {
        if (e.key === "Enter" && !e.shiftKey && !e.isComposing) beforeSend(e.target.closest?.("form"));
        const editor = e.target.closest?.(selector);
        const id = key();
        if (editor && id && (e.key === "Backspace" || e.key === "Delete")) setTimeout(() => {
            if (editor.isConnected && key() === id) save(id, text(editor));
        }, 0);
    }, true);

    function sync() {
        const editor = document.querySelector(selector);
        const id = key();
        if (pending && editor && !text(editor) && (pending.id === id || pending.id === prefix + "new")) {
            if (localStorage.getItem(pending.id) === pending.value) localStorage.removeItem(pending.id);
            pending = null;
        }
        if (editor === bound && id === route) return;
        clearTimeout(timer);
        editorObserver?.disconnect();
        bound = editor;
        route = id;
        if (!editor || !id) return;
        // CodeMirror also applies edits as DOM transactions without a native input event.
        editorObserver = new MutationObserver(() => {
            if (editor.isConnected && key() === id && text(editor)) save(id, text(editor));
        });
        editorObserver.observe(editor, {subtree:true, childList:true, characterData:true});
        // Let the UI apply its own in-memory draft first when switching conversations.
        timer = setTimeout(() => {
            if (!editor.isConnected || key() !== id || text(editor)) return;
            const draft = localStorage.getItem(id);
            if (!draft) return;
            if (editor.tagName === "TEXTAREA") {
                editor.value = draft;
                editor.dispatchEvent(new Event("input", {bubbles:true}));
            } else if (editor.cmTile?.view?.dispatch) {
                editor.cmTile.view.dispatch({changes: {from:0, insert:draft}, selection: {anchor:draft.length}});
            } else {
                const transfer = new DataTransfer();
                transfer.setData("text/plain", draft);
                editor.dispatchEvent(new ClipboardEvent("paste", {clipboardData:transfer, bubbles:true, cancelable:true}));
            }
        }, 120);
    }
    new MutationObserver(sync).observe(document.body, {subtree:true, childList:true, characterData:true});
    window.addEventListener("hashchange", sync);
    sync();
})();
