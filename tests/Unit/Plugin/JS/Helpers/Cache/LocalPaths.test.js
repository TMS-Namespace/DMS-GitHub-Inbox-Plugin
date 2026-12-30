// LocalPaths.test.js - file URLs from Qt become plain local paths for process arguments, and local folders become file URLs for links.

"use strict";

const assert = require("node:assert/strict");
const { createRegistry, loadModule } = require("../../../../../Helpers/QmlJavaScript");
const localPaths = loadModule("src/Plugin/JS/Helpers/Cache/LocalPaths.js", createRegistry());

assert.equal(localPaths.fromUrl("file:///home/nd/a%20b/Script.sh"), "/home/nd/a b/Script.sh");
assert.equal(localPaths.fromUrl("/already/local.sh"), "/already/local.sh");

// A folder becomes a file URL in which every character that could end or change the path is encoded, and the URL converts back to the same folder.
assert.equal(
    localPaths.toUrl("/home/nd/.cache/dms-github-inbox-plugin"),
    "file:///home/nd/.cache/dms-github-inbox-plugin"
);
assert.equal(localPaths.toUrl("/home/nd/a b/cache#1?x"), "file:///home/nd/a%20b/cache%231%3Fx");
assert.equal(localPaths.fromUrl(localPaths.toUrl("/home/nd/a b/cache#1?x")), "/home/nd/a b/cache#1?x");

console.log("Local path tests passed");
