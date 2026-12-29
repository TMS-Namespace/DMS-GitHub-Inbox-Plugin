// Scripts.test.js - checks the shell files that the plugin services start.

"use strict";

const assert = require("node:assert/strict");
const path = require("node:path");
const { spawnSync } = require("node:child_process");

const scriptsDirectory = path.resolve(__dirname, "../../../../../../src/Plugin/QML/Services/Scripts");
const scripts = ["ValidateAvatars.sh", "ResetCache.sh", "ResolveCacheRoot.sh", "CheckDependencies.sh"];

// Every script must at least parse; behaviour is covered by the tests that run them.
for (const name of scripts) {
    const syntax = spawnSync("bash", ["-n", path.join(scriptsDirectory, name)], { encoding: "utf8" });
    assert.equal(syntax.status, 0, name + ": " + syntax.stderr);
}

// The dependency check reports only the commands that are missing.
const dependencies = spawnSync(
    "bash",
    [path.join(scriptsDirectory, "CheckDependencies.sh"), "bash", "definitely-missing-command-xyz"],
    { encoding: "utf8" }
);
assert.equal(dependencies.stdout.trim(), "definitely-missing-command-xyz");

console.log("Service script tests passed");
