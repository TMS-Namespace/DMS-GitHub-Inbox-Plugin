// CacheBackgroundWorker.test.js - verifies cache worker error and success paths.

"use strict";

const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");

const sourcePath = path.resolve(__dirname, "../../../../../src/Plugin/JS/BackgroundWorkers/CacheBackgroundWorker.js");
const sentMessages = [];
const workerScript = { onMessage: null, sendMessage: (message) => sentMessages.push(message) };
const { createRegistry, loadModule } = require("../../../../Helpers/QmlJavaScript");
loadModule("src/Plugin/JS/BackgroundWorkers/CacheBackgroundWorker.js", createRegistry(), {
    WorkerScript: workerScript
});

// Request sequence numbers, one per case, so each reply can be matched to the request that caused it.
const STRINGIFY_SEQUENCE = 3;
const STRINGIFY_FAILURE_SEQUENCE = 4;
const INVALID_SHAPE_SEQUENCE = 5;
const UNSAFE_AVATAR_SEQUENCE = 6;
const NULL_NOTIFICATION_SEQUENCE = 7;

const validCache = {
    version: 1,
    lastFetched: 0,
    notifications: [],
    authorsByThread: {},
    authorFetchedAt: {},
    avatarMap: {}
};
workerScript.onMessage({ action: "parseCache", seq: 1, text: JSON.stringify(validCache) });
assert.equal(sentMessages.pop().data.version, 1);

workerScript.onMessage({ action: "parseCache", seq: 2, text: "{" });
const parseError = sentMessages.pop();
assert.equal(parseError.action, "cacheError");
assert.equal(parseError.seq, 2);

workerScript.onMessage({
    action: "parseCache",
    seq: INVALID_SHAPE_SEQUENCE,
    text: JSON.stringify({ ...validCache, notifications: {} })
});
const invalidShapeError = sentMessages.pop();
assert.equal(invalidShapeError.action, "cacheError");
assert.match(invalidShapeError.failure.details, /notifications are invalid/);

workerScript.onMessage({
    action: "parseCache",
    seq: UNSAFE_AVATAR_SEQUENCE,
    text: JSON.stringify({ ...validCache, avatarMap: { "../../outside": { localFile: "outside.png" } } })
});
const unsafeAvatarLoginError = sentMessages.pop();
assert.equal(unsafeAvatarLoginError.action, "cacheError");
assert.match(unsafeAvatarLoginError.failure.details, /invalid avatar login/);

workerScript.onMessage({ action: "stringifyCache", seq: STRINGIFY_SEQUENCE, payload: validCache });
assert.equal(JSON.parse(sentMessages.pop().text).version, 1);

workerScript.onMessage({ action: "stringifyCache", seq: STRINGIFY_FAILURE_SEQUENCE, payload: undefined });
const stringifyError = sentMessages.pop();
assert.equal(stringifyError.action, "cacheError");
assert.equal(stringifyError.operation, "stringifyCache");

console.log("Cache worker behavior tests passed");
workerScript.onMessage({
    action: "parseCache",
    seq: NULL_NOTIFICATION_SEQUENCE,
    text: JSON.stringify({ ...validCache, notifications: [null] })
});
assert.equal(sentMessages.pop().failure.name, "PluginError");
