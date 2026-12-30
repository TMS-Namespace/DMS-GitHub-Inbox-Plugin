// FindDmsSource.test.js - checks which Dux source folder the audits and native checks pick.

"use strict";

const assert = require("node:assert/strict");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const { findDmsSource } = require("../../Helpers/FindDmsSource");

const directory = fs.mkdtempSync(path.join(os.tmpdir(), "github-inbox-dms-"));
const packaged = path.join(directory, "packaged");
const runtime = path.join(directory, "runtime");
// Modification times in seconds for the three candidate roots: an older runtime copy, a newer one and the packaged copy.
const OLDER_ROOT_MODIFIED_SECONDS = 1000;
const NEWER_ROOT_MODIFIED_SECONDS = 2000;
const PACKAGED_ROOT_MODIFIED_SECONDS = 500;

// Create a minimal source tree with the given modification time.
function createRoot(root, modifiedSeconds) {
    fs.mkdirSync(path.join(root, "DCommon", "Widgets"), { recursive: true });
    fs.utimesSync(root, modifiedSeconds, modifiedSeconds);
    return root;
}

try {
    assert.equal(findDmsSource({ DMS_SOURCE_ROOT: "/explicit" }, packaged, runtime), "/explicit");
    assert.equal(findDmsSource({}, packaged, runtime), packaged);
    createRoot(path.join(runtime, "dms-shell", "older"), OLDER_ROOT_MODIFIED_SECONDS);
    const newer = createRoot(path.join(runtime, "dms-shell", "newer"), NEWER_ROOT_MODIFIED_SECONDS);
    assert.equal(findDmsSource({}, packaged, runtime), newer);
    createRoot(packaged, PACKAGED_ROOT_MODIFIED_SECONDS);
    assert.equal(findDmsSource({}, packaged, runtime), packaged);
} finally {
    fs.rmSync(directory, { recursive: true, force: true });
}

console.log("Dux source lookup tests passed");
