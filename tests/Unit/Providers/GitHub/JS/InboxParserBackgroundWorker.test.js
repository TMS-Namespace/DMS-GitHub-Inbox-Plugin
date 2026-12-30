// InboxParserBackgroundWorker.test.js - exercises WorkerScript parser behavior.

"use strict";

const assert = require("node:assert/strict");
const sentMessages = [];
const workerScript = { onMessage: null, sendMessage: (message) => sentMessages.push(message) };
const { createRegistry, loadModule } = require("../../../../Helpers/QmlJavaScript");
const gitHubConstants = loadModule("src/Providers/GitHub/JS/GitHubConstants.js", createRegistry()).create();

// Sequence numbers echoed back by the parser: one for the parse that succeeds and one for the parse that fails.
const PARSE_SEQUENCE = 4;
const INCOMPLETE_PARSE_SEQUENCE = 5;
const context = loadModule("src/Providers/GitHub/JS/InboxParserBackgroundWorker.js", createRegistry(), {
    WorkerScript: workerScript
});
assert.equal(
    context.AuthorParser.normalizeSubjectApiUrl("https://api.github.com/repos/o/r/issues/42?per_page=100"),
    "https://api.github.com/repos/o/r/issues/42"
);
assert.equal(context.AuthorParser.normalizeSubjectApiUrl("https://api.github.com/repos/o/../secret"), "");

const notification = (threadId, updatedAt) => ({
    id: threadId,
    unread: true,
    updated_at: updatedAt,
    subject: { type: "PullRequest", title: "Update", url: `https://api.github.com/repos/o/r/pulls/${threadId}` },
    repository: { full_name: "o/r", html_url: "https://github.com/o/r", owner: { login: "o" } }
});

const boundary = "PAGE_BOUNDARY";
workerScript.onMessage({
    seq: PARSE_SEQUENCE,
    payloadText: [
        JSON.stringify([notification("42", "2026-04-03T00:00:00Z")]),
        JSON.stringify([notification("41", "2026-04-02T00:00:00Z")]),
        JSON.stringify([notification("41", "2026-04-02T00:00:00Z")]),
        "[]"
    ].join(`\n${boundary}\n`),
    separator: boundary,
    allSegmentCount: 2,
    participatingSegmentCount: 2,
    chunkSize: gitHubConstants.messagesParseChunkSize
});

assert.equal(sentMessages[0].phase, "begin");
assert.equal(sentMessages[0].totalCount, 2);
assert.equal(sentMessages[1].phase, "chunk");
assert.equal(sentMessages[1].isLast, true);
assert.equal(sentMessages[1].items.find((item) => item.threadId === "41").participated, true);
assert.equal(sentMessages[1].items.find((item) => item.threadId === "42").participated, false);
assert.equal(sentMessages[1].items.find((item) => item.threadId === "42").updatedAt, "2026-04-03T00:00:00Z");
assert.equal(
    sentMessages[1].items.find((item) => item.threadId === "42").updatedAtMs,
    Date.parse("2026-04-03T00:00:00Z")
);

// The participating list may end before the inbox list does.
sentMessages.length = 0;
workerScript.onMessage({
    seq: PARSE_SEQUENCE,
    payloadText: [
        JSON.stringify([notification("42", "2026-04-03T00:00:00Z")]),
        JSON.stringify([notification("41", "2026-04-02T00:00:00Z")]),
        JSON.stringify([notification("41", "2026-04-02T00:00:00Z")])
    ].join(`\n${boundary}\n`),
    separator: boundary,
    allSegmentCount: 2,
    participatingSegmentCount: 1
});
assert.equal(sentMessages[0].totalCount, 2);
assert.equal(sentMessages[1].items.find((item) => item.threadId === "41").participated, true);

sentMessages.length = 0;
workerScript.onMessage({ seq: INCOMPLETE_PARSE_SEQUENCE, payloadText: "[]", allSegmentCount: 1, separator: boundary });
assert.match(sentMessages[0].error, /incomplete/i);
assert.equal(sentMessages[0].failure.name, "PluginError");
assert.equal(sentMessages[0].failure.retryable, true);

// A parse that throws still answers with no authors, so the author worker releases the request's slot.
const FAILED_PARSE_GENERATION = 7;
const throwingSplitToken = {
    toString() {
        throw new TypeError("unreadable split token");
    }
};
sentMessages.length = 0;
workerScript.onMessage({
    action: "parseAuthors",
    generation: FAILED_PARSE_GENERATION,
    threadId: "42",
    updatedAt: "2026-10-24T10:00:00Z",
    buffer: "payload",
    splitToken: throwingSplitToken,
    requestedUrls: []
});
assert.equal(sentMessages.length, 1);
assert.equal(sentMessages[0].action, "authorsResult");
assert.equal(sentMessages[0].generation, FAILED_PARSE_GENERATION);
assert.equal(sentMessages[0].threadId, "42");
assert.equal(sentMessages[0].authors.length, 0);
assert.match(sentMessages[0].parseError, /unreadable split token/);

console.log("Inbox parser behavior tests passed");
