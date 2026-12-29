// CacheSerialization.test.js - covers cache format adapters and older cache files.

"use strict";

const assert = require("node:assert/strict");
const { createRegistry, loadModule } = require("../../../../Helpers/QmlJavaScript");
const cache = loadModule("src/Plugin/JS/Storage/CacheSerialization.js", createRegistry());
const { millisecondsPerSecond } = loadModule("src/Plugin/JS/Helpers/PluginJsConstants.js", createRegistry());

// Sample last-fetch timestamp of the plain payload, and of the payload that carries a poll schedule.
const PLAIN_LAST_FETCHED_SAMPLE = 42;
const SCHEDULED_LAST_FETCHED_SAMPLE = 1000;
// Saved poll interval in seconds, and the same interval in milliseconds as the cache stores it.
const SCHEDULED_POLL_SECONDS = 120;
const SCHEDULED_POLL_INTERVAL_MS = SCHEDULED_POLL_SECONDS * millisecondsPerSecond;
// A thread id that is a number instead of a string, which the cache must reject.
const NUMERIC_THREAD_ID = 42;

const payload = cache.decodePayload(
    {
        ...cache.emptyPayload(),
        version: 1,
        lastFetched: PLAIN_LAST_FETCHED_SAMPLE,
        notifications: [{ threadId: "thread-a" }],
        doneThreadState: ["thread-a"]
    },
    1
);
assert.equal(payload.lastFetched, PLAIN_LAST_FETCHED_SAMPLE);
// Done records written by earlier versions are dropped.
assert.equal("doneThreadState" in payload, false);
const scheduled = cache.decodePayload(
    {
        ...cache.emptyPayload(),
        version: 1,
        lastFetched: SCHEDULED_LAST_FETCHED_SAMPLE,
        pollIntervalMs: SCHEDULED_POLL_INTERVAL_MS
    },
    1
);
assert.equal(scheduled.pollIntervalMs, SCHEDULED_POLL_INTERVAL_MS);
assert.equal(cache.serializePayload(scheduled).pollIntervalMs, SCHEDULED_POLL_INTERVAL_MS);
assert.equal(
    cache.decodePayload({ ...scheduled, pollIntervalMs: String(SCHEDULED_POLL_INTERVAL_MS) }, 1).pollIntervalMs,
    0
);
assert.throws(
    () => cache.decodePayload({ version: 2, notifications: [{ threadId: "new" }] }, 1),
    (error) => error.name === "PluginError"
);
for (const notification of [null, [], {}, { threadId: NUMERIC_THREAD_ID }, { threadId: "" }])
    assert.throws(
        () => cache.decodePayload({ ...payload, notifications: [notification] }, 1),
        (error) => error.name === "PluginError" && /notification record/.test(error.details)
    );
for (const avatarMap of [{ "../outside": { localFile: "outside.png" } }, { octo: { localFile: "../outside.png" } }])
    assert.throws(
        () => cache.decodePayload({ ...payload, avatarMap }, 1),
        (error) => error.name === "PluginError" && /avatar/.test(error.details)
    );
assert.equal(
    cache.avatarLocalUrl({ localFile: "octo.png" }, "/cache/root", "avatars"),
    "file:///cache/root/avatars/octo.png"
);
// Accept current and legacy cache records, but never resolve paths outside the avatar directory.
assert.equal(
    cache.avatarLocalUrl({ localFile: "renovate[bot].png" }, "/cache/root", "avatars"),
    "file:///cache/root/avatars/renovate[bot].png"
);
assert.equal(
    cache.avatarLocalUrl({ localUrl: "file:///cache/root/avatars/octo.png" }, "/cache/root", "avatars"),
    "file:///cache/root/avatars/octo.png"
);
for (const filename of [
    "../../outside.png",
    "/outside.png",
    "%2e%2e.png",
    "octo.png?secret",
    "octo.png#fragment",
    "bad name.png",
    "octo.svg"
])
    assert.equal(cache.avatarLocalUrl({ localFile: filename }, "/cache/root", "avatars"), "");
assert.equal(cache.avatarLocalUrl({ localUrl: "file:///outside/octo.png" }, "/cache/root", "avatars"), "");
assert.equal(
    cache.avatarLocalUrl({ localUrl: "file:///cache/root/avatars/../outside.png" }, "/cache/root", "avatars"),
    ""
);
console.log("Cache serialization tests passed.");
