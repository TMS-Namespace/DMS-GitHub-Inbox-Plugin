// FetchInbox.test.js - runs the fetch script against a fake curl to check where each page list stops.

"use strict";

const assert = require("node:assert/strict");
const childProcess = require("node:child_process");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");

const script = path.resolve(__dirname, "../../../src/QML/BackgroundWorkers/FetchInbox.sh");
const directory = fs.mkdtempSync(path.join(os.tmpdir(), "github-inbox-fetch-"));
// Each list holds the number of threads given by the environment, served two per page.
const fakeCurl = `#!/bin/sh
cat >/dev/null
for url; do :; done
case "$url" in *participating=true*) total=$PARTICIPATING_THREADS ;; *) total=$INBOX_THREADS ;; esac
count=$((total - (\${url##*page=} - 1) * 2))
[ "$count" -gt 2 ] && count=2
[ "$count" -lt 0 ] && count=0
jq -nc "[range($count) | {}]"
`;

// Return the page counts the script reports for the given list sizes and page limit.
function fetchPages(inboxThreads, participatingThreads, pageLimit) {
    const result = childProcess.spawnSync(
        "bash",
        [script, "SPLIT", "2", String(pageLimit), "1", "1", "accept", "version", "url", "0", "1", "0", "1"],
        {
            input: "token\n",
            encoding: "utf8",
            env: {
                PATH: `${directory}:${process.env.PATH}`,
                INBOX_THREADS: String(inboxThreads),
                PARTICIPATING_THREADS: String(participatingThreads)
            }
        }
    );
    assert.equal(result.status, 0, result.stderr);
    return [/__GH_FETCH_PAGES=(\d+)/, /__GH_FETCH_PARTICIPATING_PAGES=(\d+)/].map((marker) =>
        Number(result.stderr.match(marker)[1])
    );
}

try {
    fs.writeFileSync(path.join(directory, "curl"), fakeCurl, { mode: 0o755 });
    // The page limit stops both lists.
    assert.deepEqual(fetchPages(20, 20, 5), [5, 5]);
    // A shorter participating list stops at its own last page.
    assert.deepEqual(fetchPages(20, 3, 5), [5, 2]);
    // A short inbox ends before the limit.
    assert.deepEqual(fetchPages(3, 0, 5), [2, 1]);
    assert.deepEqual(fetchPages(0, 0, 5), [1, 1]);
} finally {
    fs.rmSync(directory, { recursive: true, force: true });
}

console.log("Inbox fetch script tests passed");
