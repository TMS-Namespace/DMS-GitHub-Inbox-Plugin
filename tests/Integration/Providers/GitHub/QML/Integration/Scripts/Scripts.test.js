// Scripts.test.js - checks the shell and jq files that the GitHub provider's requests run.

"use strict";

const assert = require("node:assert/strict");
const path = require("node:path");
const { spawnSync } = require("node:child_process");

const scriptsDirectory = path.resolve(__dirname, "../../../../../../../src/Providers/GitHub/QML/Integration/Scripts");
const scripts = ["ExtractAuthors.sh", "FetchAuthors.sh", "FetchInbox.sh"];

// Every script must at least parse; behaviour is covered by the tests that run them.
for (const name of scripts) {
    const syntax = spawnSync("bash", ["-n", path.join(scriptsDirectory, name)], { encoding: "utf8" });
    assert.equal(syntax.status, 0, name + ": " + syntax.stderr);
}

// The jq program must compile and extract the author from a workflow-run response.
const sample = JSON.stringify({
    html_url: "https://github.com/apps/dependabot",
    actor: {
        login: "octocat",
        html_url: "https://github.com/octocat",
        avatar_url: "https://avatars.example/octocat.png"
    }
});
const extracted = spawnSync("jq", ["-c", "-f", path.join(scriptsDirectory, "ExtractAuthors.jq")], {
    input: sample,
    encoding: "utf8"
});
assert.equal(extracted.status, 0, extracted.stderr);
const parsed = JSON.parse(extracted.stdout);
assert.equal(parsed.authors[0].login, "octocat");
assert.equal(parsed.subjectWebUrl, "https://github.com/apps/dependabot");

console.log("GitHub provider script tests passed");
