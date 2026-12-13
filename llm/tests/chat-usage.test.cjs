const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");
const { webcrypto } = require("node:crypto");

function bridge(fetch) {
    const events = [];
    const window = { fetch, webkit: { messageHandlers: { agxUsage: {
        postMessage(event) { events.push(event.state); }
    } } } };
    const location = new URL("http://127.0.0.1:8080");
    vm.runInNewContext(fs.readFileSync(path.join(__dirname, "../gui/chat-links.js"), "utf8"),
        { window, location, crypto: webcrypto, URL, Request, Response, ReadableStream });
    return { events, send: () => window.fetch("/v1/chat/completions", {
        method: "POST", body: JSON.stringify({ messages: [{role: "user", content: "hello"}] })
    }) };
}

test("records the full stream, including bytes after headers", async () => {
    let source;
    const stream = new ReadableStream({ start(controller) { source = controller; } });
    const {events, send} = bridge(async () => new Response(stream));
    const response = await send();
    assert.deepEqual(events, ["start"]);
    const text = response.text();
    source.enqueue(new TextEncoder().encode("응답"));
    source.close();
    assert.equal(await text, "응답");
    assert.deepEqual(events, ["start", "done"]);
});

test("propagates consumer cancellation to the original stream", async () => {
    let cancelled = false;
    const {events, send} = bridge(async () => new Response(new ReadableStream({
        cancel() { cancelled = true; }
    })));
    const response = await send();
    await response.body.cancel();
    assert.equal(cancelled, true);
    assert.deepEqual(events, ["start", "cancelled"]);
});

test("records a failed request", async () => {
    const {events, send} = bridge(async () => new Response("failed", { status: 503 }));
    assert.equal((await send()).status, 503);
    assert.deepEqual(events, ["start", "failed"]);
});
