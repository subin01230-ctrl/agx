// Runs only in an inert, app-created document in WebKit's isolated content world.
// A localhost port is part of an IndexedDB origin, even when both ports lead to the same AGX.
const name = "LlamaUi";
const tables = ["conversations", "messages", "groups"];
const checkpointKey = "agx.chat.departure.v1";
const isAppKey = k => k === "agx.chat.excerpts.v1" || k.startsWith("agx.chat.draft.v1.");
const request = r => new Promise((resolve, reject) => {
    r.onsuccess = () => resolve(r.result);
    r.onerror = () => reject(r.error);
});
const existing = (await indexedDB.databases()).find(info => info.name === name);
const stamp = row => row.lastModified ?? row.updatedAt ?? null;

if (operation === "export") {
    const extras = Object.fromEntries(Object.keys(localStorage).filter(isAppKey).map(k => [k, localStorage.getItem(k)]));
    const data = {version: 0, schemas: [], rows: {}, extras};
    if (existing) {
        const db = await request(indexedDB.open(name));
        try {
            const names = tables.filter(t => db.objectStoreNames.contains(t));
            if (!names.includes("conversations") || !names.includes("messages")) throw Error("대화 저장 형식을 확인할 수 없습니다.");
            const tx = db.transaction(names, "readonly");
            data.version = db.version;
            await Promise.all(names.map(async table => {
                const store = tx.objectStore(table);
                data.schemas.push({name: table, keyPath: store.keyPath, autoIncrement: store.autoIncrement,
                    indexes: Array.from(store.indexNames, key => {
                        const i = store.index(key);
                        return {name: key, keyPath: i.keyPath, unique: i.unique, multiEntry: i.multiEntry};
                    })});
                data.rows[table] = await request(store.getAll());
            }));
        } finally { db.close(); }
    }
    const checkpoint = {extras: Object.keys(extras)};
    for (const t of ["groups", "conversations"]) checkpoint[t] = (data.rows[t] || []).map(r => [r.id, stamp(r)]);
    localStorage.setItem(checkpointKey, JSON.stringify(checkpoint));
    return (data.version || Object.keys(extras).length) ? JSON.stringify(data) : "";
}

const data = JSON.parse(snapshot);
const checkpoint = !initial && JSON.parse(localStorage.getItem(checkpointKey) || "{}");
if (data.version) {
    const open = indexedDB.open(name, Math.max(data.version, existing?.version || 0));
    open.onupgradeneeded = () => {
        for (const schema of data.schemas) {
            const store = open.result.objectStoreNames.contains(schema.name)
                ? open.transaction.objectStore(schema.name)
                : open.result.createObjectStore(schema.name, {keyPath: schema.keyPath, autoIncrement: schema.autoIncrement});
            for (const i of schema.indexes) {
                if (!store.indexNames.contains(i.name)) store.createIndex(i.name, i.keyPath, {unique: i.unique, multiEntry: i.multiEntry});
            }
        }
    };
    const db = await request(open);
    try {
        const tx = db.transaction(Object.keys(data.rows), "readwrite");
        const done = new Promise((resolve, reject) => {
            tx.oncomplete = resolve;
            tx.onabort = () => reject(tx.error || Error("대화 복원이 중단됐습니다."));
        });
        try {
            for (const t of ["conversations", "groups"]) {
                if (!data.rows[t]) continue;
                const store = tx.objectStore(t);
                const before = new Map((await request(store.getAll())).map(row => [row.id, row]));
                const incoming = new Map(data.rows[t].map(row => [row.id, row]));
                const baseline = new Map(checkpoint?.[t] || []);
                const changed = new Set();
                for (const [id, row] of incoming) {
                    const other = before.get(id);
                    if (other && stamp(other) > stamp(row) && baseline.get(id) !== stamp(other)) continue;
                    store.put(row);
                    changed.add(id);
                }
                for (const [id, row] of before) {
                    if (!incoming.has(id) && baseline.has(id) && baseline.get(id) === stamp(row)) {
                        // This record was deleted while the other port was active.
                        store.delete(id);
                        changed.add(id);
                    }
                }
                if (t === "conversations") {
                    const messages = tx.objectStore("messages");
                    const index = messages.index("convId");
                    const keys = await Promise.all(Array.from(changed, id => request(index.getAllKeys(id))));
                    for (const list of keys) for (const key of list) messages.delete(key);
                    for (const m of data.rows.messages) if (changed.has(m.convId)) messages.put(m);
                }
            }
            await done;
        } catch (error) {
            try { tx.abort(); } catch {}
            await done.catch(() => {});
            throw error;
        }
    } finally { db.close(); }
}
for (const k of checkpoint?.extras || []) {
    if (isAppKey(k) && !(k in data.extras)) localStorage.removeItem(k);
}
for (const [k, v] of Object.entries(data.extras)) {
    if (isAppKey(k) && (!initial || localStorage.getItem(k) === null)) localStorage.setItem(k, v);
}
return true;
