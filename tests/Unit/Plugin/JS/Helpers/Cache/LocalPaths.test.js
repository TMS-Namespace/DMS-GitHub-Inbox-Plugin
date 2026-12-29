// LocalPaths.test.js - file URLs from Qt become plain local paths for process arguments.

"use strict";

const assert = require("node:assert/strict");
const { createRegistry, loadModule } = require("../../../../../Helpers/QmlJavaScript");
const localPaths = loadModule("src/Plugin/JS/Helpers/Cache/LocalPaths.js", createRegistry());

assert.equal(localPaths.fromUrl("file:///home/nd/a%20b/Script.sh"), "/home/nd/a b/Script.sh");
assert.equal(localPaths.fromUrl("/already/local.sh"), "/already/local.sh");

console.log("Local path tests passed");
