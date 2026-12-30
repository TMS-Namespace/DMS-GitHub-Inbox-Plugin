// GitHubHelpers.test.js - performs a read-only authenticated GitHub inbox request.

"use strict";

const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");
const { createRegistry, loadModule } = require("../../../../Helpers/QmlJavaScript");

const repositoryRoot = path.resolve(__dirname, "../../../../../");
const token = process.env.GITHUB_TOKEN;
// Notifications requested and accepted by this read-only check, so the response stays small.
const MAXIMUM_NOTIFICATIONS = 5;
// HTTP status that a successful GitHub inbox request returns.
const HTTP_STATUS_OK = 200;
// Time in milliseconds that the request may wait before it is abandoned: the same limit the product's GitHub requests use.
const REQUEST_TIMEOUT_MS =
    Number(loadModule("src/Providers/GitHub/JS/GitHubConstants.js", createRegistry()).create().maxTimeSeconds) *
    loadModule("src/Plugin/JS/Helpers/PluginJsConstants.js", createRegistry()).millisecondsPerSecond;

// Exercise the same module graph as the runtime provider facade.
function loadGitHubHelpers() {
    return loadModule("src/Providers/GitHub/JS/GitHubHelpers.js", createRegistry());
}

async function main() {
    const response = await fetch(
        `https://api.github.com/notifications?per_page=${MAXIMUM_NOTIFICATIONS}&all=true&is_done=false`,
        {
            headers: {
                Accept: "application/vnd.github+json",
                Authorization: `Bearer ${token}`,
                "X-GitHub-Api-Version": "2022-11-28"
            },
            signal: AbortSignal.timeout(REQUEST_TIMEOUT_MS)
        }
    );
    assert.equal(response.status, HTTP_STATUS_OK, `GitHub returned HTTP ${response.status}.`);

    const payloadText = await response.text();
    const parsed = loadGitHubHelpers().parseMessagesPayload(payloadText);
    assert.equal(typeof parsed.error, "undefined", "GitHub inbox response did not parse.");
    assert.ok(Array.isArray(parsed.items), "Parsed notifications should be a list.");
    assert.ok(parsed.items.length <= MAXIMUM_NOTIFICATIONS, "The test must keep its response bounded.");
    process.stdout.write(`Live GitHub inbox request passed (${parsed.items.length} notifications).\n`);
}

if (!token) {
    process.stderr.write("Set GITHUB_TOKEN to run the opt-in GitHub integration test.\n");
    process.exitCode = 1;
} else {
    main().catch((error) => {
        process.stderr.write(`Live GitHub inbox request failed: ${error.message}\n`);
        process.exitCode = 1;
    });
}
