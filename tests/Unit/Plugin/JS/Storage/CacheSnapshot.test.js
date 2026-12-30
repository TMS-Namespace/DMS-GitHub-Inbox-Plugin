// CacheSnapshot.test.js - verifies the avatar file map and worker requests that the cache writes to disk.

"use strict";

const assert = require("node:assert/strict");
const { createRegistry, loadModule } = require("../../../../Helpers/QmlJavaScript");
const snapshot = loadModule("src/Plugin/JS/Storage/CacheSnapshot.js", createRegistry());

// Results come from a separate VM context, so they are copied into this realm before comparing.
const clean = (value) => JSON.parse(JSON.stringify(value));

// Each cached avatar is saved under its login with the png extension.
assert.deepEqual(clean(snapshot.buildAvatarFileMap({ octo: "file:///cache/avatars/octo.png", "dev-2": "file:///x" })), {
    octo: { localFile: "octo.png" },
    "dev-2": { localFile: "dev-2.png" }
});
assert.deepEqual(clean(snapshot.buildAvatarFileMap({})), {});

// The stringify request carries the sequence number and the payload unchanged.
const payload = { version: 1, notifications: [] };
const STRINGIFY_SEQUENCE = 7;
assert.deepEqual(clean(snapshot.buildStringifyCacheRequest(STRINGIFY_SEQUENCE, payload)), {
    action: "stringifyCache",
    seq: STRINGIFY_SEQUENCE,
    payload
});

console.log("CacheSnapshot tests passed");
