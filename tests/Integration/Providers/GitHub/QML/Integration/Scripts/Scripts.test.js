// Scripts.test.js - checks the shell and jq files that the GitHub provider's requests run.

"use strict";

const assert = require("node:assert/strict");
const http = require("node:http");
const path = require("node:path");
const { spawn, spawnSync } = require("node:child_process");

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

// FetchAuthors.sh must fail the run when GitHub answers with an HTTP error, so the error body is never parsed as author data.
const CURL_HTTP_ERROR_EXIT_CODE = 22;
const HTTP_OK = 200;
const HTTP_FORBIDDEN = 403;
const SPLIT_TOKEN = "__SPLIT_TEST__";
const RATE_LIMIT_BODY = '{"message":"API rate limit exceeded"}';

// Run FetchAuthors.sh against the URLs, with the token on stdin as the provider sends it.
function runFetchAuthors(bashPath, urls) {
    return new Promise((resolve, reject) => {
        const child = spawn(bashPath, [
            path.join(scriptsDirectory, "FetchAuthors.sh"),
            SPLIT_TOKEN,
            "5",
            "5",
            "application/json",
            "2022-11-28",
            "0",
            "1",
            ...urls
        ]);
        let stdout = "";
        child.stdout.setEncoding("utf8");
        child.stdout.on("data", (chunk) => {
            stdout += chunk;
        });
        child.stderr.resume();
        child.on("error", reject);
        child.on("close", (code) => resolve({ code, stdout }));
        child.stdin.end("test-only-token\n");
    });
}

async function checkFetchAuthorsFailsOnHttpErrors() {
    const bashPath = spawnSync("bash", ["-c", "command -v bash"], { encoding: "utf8" }).stdout.trim();
    const server = http.createServer((request, response) => {
        if (request.url === "/subject") {
            response.writeHead(HTTP_OK, { "content-type": "application/json" });
            response.end('{"ok":true}');
            return;
        }
        response.writeHead(HTTP_FORBIDDEN, { "content-type": "application/json" });
        response.end(RATE_LIMIT_BODY);
    });
    await new Promise((resolve) => server.listen(0, "127.0.0.1", resolve));
    try {
        const base = "http://127.0.0.1:" + server.address().port;

        const success = await runFetchAuthors(bashPath, [base + "/subject"]);
        assert.equal(success.code, 0);
        assert.match(success.stdout, /"ok":true/);
        assert.ok(success.stdout.includes(SPLIT_TOKEN));

        const limited = await runFetchAuthors(bashPath, [base + "/limited"]);
        assert.equal(limited.code, CURL_HTTP_ERROR_EXIT_CODE);
        assert.equal(limited.stdout.includes("rate limit"), false);

        // A later failure fails the whole run, so the earlier body is not treated as a complete result.
        const partial = await runFetchAuthors(bashPath, [base + "/subject", base + "/limited"]);
        assert.equal(partial.code, CURL_HTTP_ERROR_EXIT_CODE);
        assert.equal(partial.stdout.includes("rate limit"), false);
    } finally {
        server.close();
    }
}

checkFetchAuthorsFailsOnHttpErrors().then(
    () => console.log("GitHub provider script tests passed"),
    (error) => {
        console.error(error);
        process.exitCode = 1;
    }
);
