// GitHubProviderApi.test.js - verifies the GitHub provider's request builders, result readers and URL rules through the registry facade.

"use strict";

const assert = require("node:assert/strict");
const { createRegistry, loadModule } = require("../../../../Helpers/QmlJavaScript");
const registry = createRegistry();

const providerRegistry = loadModule("src/Plugin/JS/Helpers/Providers/ProviderRegistry.js", registry);
const gitHubEntry = loadModule("src/Providers/GitHub/JS/Integration/GitHubProvider.js", registry);
const gitHubConstants = loadModule("src/Providers/GitHub/JS/GitHubConstants.js", registry).create();
const { millisecondsPerSecond } = loadModule("src/Plugin/JS/Helpers/PluginJsConstants.js", registry);

// Page limit passed to the inbox fetch request; any small positive value exercises the same path.
const INBOX_FETCH_PAGE_LIMIT = 3;
// Sequence number that the parse request must echo back.
const PARSE_REQUEST_SEQUENCE = 7;
// Calls in the fetch summary: pages, plus participating pages, plus retries.
const FETCH_SUMMARY_CALL_COUNT = 4;
// Authors shown per message and author URLs fetched per thread, as declared by the GitHub provider properties.
const DISPLAYED_AUTHORS_LIMIT = 3;
const AUTHOR_URL_FETCH_LIMIT = 8;

const runtime = {
    scripts: {
        fetchInbox: "/scripts/FetchInbox.sh",
        fetchAuthors: "/scripts/FetchAuthors.sh",
        extractAuthors: "/scripts/ExtractAuthors.sh",
        extractAuthorsFilter: "/scripts/ExtractAuthors.jq"
    }
};
const provider = providerRegistry.createProvider(gitHubEntry.create(), runtime);

// Every request is a command plus the stdin the host writes; the credential is only ever on stdin.
const token = "ghp_secret";
const inboxRequest = provider.api.buildInboxFetchRequest(token, INBOX_FETCH_PAGE_LIMIT);
assert.equal(inboxRequest.command[0], gitHubConstants.shellInterpreter);
assert.equal(inboxRequest.command[1], "/scripts/FetchInbox.sh");
assert.equal(inboxRequest.stdin, token + "\n");
assert.equal(inboxRequest.command.indexOf(token), -1);

const doneRequest = provider.api.buildThreadActionRequest(token, "done", "42");
assert.equal(doneRequest.command.indexOf("DELETE") > 0, true);
assert.equal(doneRequest.command[doneRequest.command.length - 1], "https://api.github.com/notifications/threads/42");
assert.equal(doneRequest.stdin, "Authorization: token " + token + "\n");
// GitHub has no unread request: PATCH marks a thread read, so an unread action must not produce any request.
assert.equal(provider.api.buildThreadActionRequest(token, "unread", "42"), null);
assert.equal(provider.api.buildThreadActionRequest(token, "read", "../42"), null);
assert.equal(provider.api.buildThreadActionRequest(token, "archive", "42"), null);
assert.equal(provider.api.buildContainerReadRequest(token, "owner/repo").command.indexOf("PUT") > 0, true);
assert.equal(provider.api.buildContainerReadRequest(token, "owner/../repo"), null);
assert.equal(provider.api.buildMarkAllReadRequest(token).command.indexOf("PUT") > 0, true);

assert.equal(provider.api.readMutationResult("205").success, true);
assert.deepEqual(JSON.parse(JSON.stringify(provider.api.readMutationResult("404"))), {
    success: false,
    errorMessage: "Action failed (HTTP 404)."
});
assert.equal(provider.api.readMutationResult("").success, false);

// Fetch summaries count every page the script reports, including participation and retries.
assert.deepEqual(
    JSON.parse(
        JSON.stringify(
            provider.api.readFetchSummary([
                "unrelated line",
                "__GH_FETCH_PAGES=2",
                "__GH_FETCH_PARTICIPATING_PAGES=1",
                "__GH_FETCH_RETRIES=1"
            ])
        )
    ),
    { pageCount: 2, participatingPageCount: 1, retryCount: 1, callCount: FETCH_SUMMARY_CALL_COUNT }
);
assert.equal(provider.api.readFetchSummary(["no markers"]).callCount, 0);
assert.match(
    provider.api.describeFetchFailure("curl: (6) Could not resolve host: api.github.com"),
    /could not resolve/
);
assert.match(provider.api.describeFetchFailure("The requested URL returned error: 401"), /Authentication error/);
assert.match(provider.api.describeFetchFailure("something else"), /request failed/);

const parseRequest = provider.api.buildInboxParseRequest(PARSE_REQUEST_SEQUENCE, ["page one", "page two"], {
    pageCount: 2,
    participatingPageCount: 1
});
assert.equal(parseRequest.seq, PARSE_REQUEST_SEQUENCE);
assert.equal(parseRequest.payloadText, "page one\npage two\n");
assert.equal(parseRequest.chunkSize, gitHubConstants.messagesParseChunkSize);

// Avatars and web links are built only from validated logins and repositories.
assert.equal(
    provider.api.buildAccountAvatarUrl("renovate[bot]"),
    "https://avatars.githubusercontent.com/renovate%5Bbot%5D?size=128"
);
assert.equal(provider.api.buildAccountAvatarUrl("../unsafe"), "");
assert.equal(provider.api.isAllowedAvatarUrl(provider.api.buildAccountAvatarUrl("renovate[bot]")), true);
assert.equal(provider.api.buildContainerWebUrl("owner/repo"), "https://github.com/owner/repo");
assert.equal(provider.api.buildContainerWebUrl("owner/../repo"), "");
assert.equal(provider.api.buildAccountWebUrl("octocat"), "https://github.com/octocat");
assert.equal(provider.api.isAllowedWebUrl("https://github.com/owner/repo/pull/42"), true);
assert.equal(provider.api.isAllowedWebUrl("https://github.com.evil.test/owner/repo"), false);
assert.equal(provider.api.isAllowedWebUrl("https://github.com/owner/../secret"), false);
assert.equal(provider.api.isSafeLogin("octocat"), true);
assert.equal(provider.api.isNotificationThreadWebUrl("https://github.com/notifications/threads/42"), true);
assert.equal(provider.api.isNotificationThreadWebUrl("https://github.com/owner/repo"), false);

// Avatar downloads carry their own retry policy, which the host applies without knowing the provider.
const avatarRequest = provider.api.buildAvatarDownloadRequest(
    "https://avatars.githubusercontent.com/u/1",
    "/cache/avatars/octocat.png"
);
assert.equal(avatarRequest.command[0], "dms");
assert.equal(avatarRequest.command.indexOf("/cache/avatars/octocat.png") > 0, true);
assert.equal(avatarRequest.maximumRetries, 2);
assert.equal(avatarRequest.retryWindowMs, provider.properties.requestRetryMaxTimeSeconds * millisecondsPerSecond);
assert.equal(avatarRequest.retryDelayMs, gitHubConstants.avatarDownloadRetryDelayMs);

// Subject policy comes from the provider's rules, including the author bounds from its declaration.
assert.equal(provider.api.isCiSubjectType("CheckSuite"), true);
assert.equal(provider.api.isCiSubjectType("Issue"), false);
assert.equal(provider.api.authorFetchedAtValue("2026-01-01T00:00:00Z"), "authors-v4:2026-01-01T00:00:00Z");
assert.equal(provider.api.fetchedAtMatches("authors-v4:2026-01-01T00:00:00Z", "2026-01-01T00:00:00Z"), true);
assert.equal(provider.properties.maximumDisplayedAuthors, DISPLAYED_AUTHORS_LIMIT);
assert.equal(provider.properties.maximumAuthorUrlsPerThreadFetch, AUTHOR_URL_FETCH_LIMIT);

// The host runs each command as a process, whose arguments are text; numeric settings are converted where the command is built.
const authorUrl = "https://api.github.com/repos/owner/repo/issues/42";
const builtCommands = [
    inboxRequest,
    provider.api.buildAuthorExpansionRequest(token, [authorUrl]),
    provider.api.buildAuthorFetchRequest(token, [authorUrl]),
    avatarRequest,
    provider.api.buildThreadActionRequest(token, "read", "42")
];
for (const request of builtCommands) {
    for (const argument of request.command)
        assert.equal(typeof argument, "string", `Command argument ${argument} is not text`);
}
assert.equal(builtCommands[1].command.includes(String(gitHubConstants.authorCommandPriority)), true);

console.log("GitHub provider API tests passed");
