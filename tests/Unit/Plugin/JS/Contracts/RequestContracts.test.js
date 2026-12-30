// RequestContracts.test.js - verifies the defaults, field copies and unknown-key handling of the plain request builders.

"use strict";

const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");

const source = fs.readFileSync(
    path.resolve(__dirname, "../../../../../src/Plugin/JS/Contracts/RequestContracts.js"),
    "utf8"
);
const moduleObject = { exports: {} };
vm.runInNewContext(
    source.replace(/^\.pragma\s+library\s*$/m, "") +
        "\nmodule.exports = { createFetchRequest, createUrlRequest, createRequestOutcome, createMergeRequest };",
    { module: moduleObject }
);
const contracts = moduleObject.exports;
const clean = (value) => JSON.parse(JSON.stringify(value));

// Sample values for the request outcome: the generation counter and the process start time in milliseconds.
const SAMPLE_GENERATION = 3;
const SAMPLE_STARTED_AT_MS = 1700000000000;

// A fetch request with only the required fields gets every default the author worker relies on.
assert.deepEqual(clean(contracts.createFetchRequest({ threadId: "7", subjectApiUrl: "https://api.example/pulls/7" })), {
    threadId: "7",
    subjectApiUrl: "https://api.example/pulls/7",
    subjectType: "",
    updatedAt: "",
    automaticPrefetch: false,
    fallbackAuthor: null,
    subjectTitle: ""
});

// Fields that are present are copied, values are normalised, and unknown keys are dropped.
const fetchRequest = contracts.createFetchRequest({
    threadId: "8",
    subjectApiUrl: "https://api.example/issues/8",
    subjectType: "Issue",
    updatedAt: "2026-10-24T10:00:00Z",
    automaticPrefetch: 1,
    fallbackAuthor: { login: "octo" },
    subjectTitle: "Bug",
    unknownKey: "ignored"
});
assert.equal(fetchRequest.automaticPrefetch, true);
assert.equal(fetchRequest.subjectType, "Issue");
assert.equal(fetchRequest.subjectTitle, "Bug");
assert.equal(fetchRequest.fallbackAuthor.login, "octo");
assert.equal("unknownKey" in fetchRequest, false);

// A URL request keeps the URL list as given and defaults the reason to an empty string.
const urls = ["https://api.example/a", "https://api.example/b"];
const urlRequest = contracts.createUrlRequest({ threadId: "9", urls: urls });
assert.equal(urlRequest.urls, urls);
assert.equal(urlRequest.reason, "");
assert.equal(urlRequest.automaticPrefetch, false);
assert.equal(urlRequest.fallbackAuthor, null);
assert.equal(urlRequest.updatedAt, "");
assert.equal(urlRequest.subjectTitle, "");
assert.equal(urlRequest.subjectType, "");
assert.deepEqual(
    clean(contracts.createUrlRequest({ threadId: "9", urls: [], automaticPrefetch: true, reason: "ci_activity" })),
    {
        threadId: "9",
        urls: [],
        updatedAt: "",
        automaticPrefetch: true,
        fallbackAuthor: null,
        subjectTitle: "",
        subjectType: "",
        reason: "ci_activity"
    }
);

// A request outcome copies the process result fields without changing them.
assert.deepEqual(
    clean(
        contracts.createRequestOutcome({
            generation: SAMPLE_GENERATION,
            exitCode: 0,
            buffer: "payload",
            bufferBytes: "payload".length,
            startedAt: SAMPLE_STARTED_AT_MS
        })
    ),
    {
        generation: SAMPLE_GENERATION,
        exitCode: 0,
        buffer: "payload",
        bufferBytes: "payload".length,
        startedAt: SAMPLE_STARTED_AT_MS
    }
);

// A merge request keeps the same object references, so the merge sees the caller's data.
const items = [{ threadId: "a" }];
const existingMessages = [{ threadId: "b" }];
const authorsByThread = { a: [] };
const cacheCoordinator = { cachedLocalAvatarUrl: () => "" };
const mergeRequest = contracts.createMergeRequest({
    items,
    existingMessages,
    authorsByThread,
    cacheCoordinator,
    cacheInitialized: true,
    unknownKey: "ignored"
});
assert.equal(mergeRequest.items, items);
assert.equal(mergeRequest.existingMessages, existingMessages);
assert.equal(mergeRequest.authorsByThread, authorsByThread);
assert.equal(mergeRequest.cacheCoordinator, cacheCoordinator);
assert.equal(mergeRequest.cacheInitialized, true);
assert.equal("unknownKey" in mergeRequest, false);

console.log("Request contract checks passed");
