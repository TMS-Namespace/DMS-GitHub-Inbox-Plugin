// Scripts.test.js - checks the shell files that the plugin services start.

"use strict";

const assert = require("node:assert/strict");
const fs = require("node:fs");
const os = require("node:os");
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

// A one-pixel PNG, so file(1) classifies it as an image.
const PNG_BASE64 = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==";
const HTML_BODY = "<html>rate limited</html>\n";

// ValidateAvatars.sh keeps images, reports missing files and removes files that file(1) identifies as something else.
const bashPath = spawnSync("bash", ["-c", "command -v bash"], { encoding: "utf8" }).stdout.trim();
const avatarScript = path.join(scriptsDirectory, "ValidateAvatars.sh");
const avatarDirectory = fs.mkdtempSync(path.join(os.tmpdir(), "avatar-validation-"));
try {
    const imagePath = path.join(avatarDirectory, "octocat.png");
    const textPath = path.join(avatarDirectory, "bogus.png");
    const missingPath = path.join(avatarDirectory, "ghost.png");
    fs.writeFileSync(imagePath, Buffer.from(PNG_BASE64, "base64"));
    fs.writeFileSync(textPath, HTML_BODY);

    const validated = spawnSync(bashPath, [avatarScript, imagePath, textPath, missingPath], { encoding: "utf8" });
    assert.equal(validated.status, 0, validated.stderr);
    assert.deepEqual(validated.stdout.trim().split("\n"), ["bogus", "ghost"]);
    assert.equal(fs.existsSync(imagePath), true);
    assert.equal(fs.existsSync(textPath), false);

    // Without file(1) the type cannot be checked, so an existing avatar is kept rather than deleted.
    fs.writeFileSync(textPath, HTML_BODY);
    const withoutFile = spawnSync(bashPath, [avatarScript, textPath], {
        encoding: "utf8",
        env: { PATH: avatarDirectory }
    });
    assert.equal(withoutFile.status, 0, withoutFile.stderr);
    assert.equal(withoutFile.stdout.trim(), "");
    assert.equal(fs.existsSync(textPath), true);
} finally {
    fs.rmSync(avatarDirectory, { recursive: true, force: true });
}

console.log("Service script tests passed");
