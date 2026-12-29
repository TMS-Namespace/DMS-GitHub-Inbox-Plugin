// GitHubHelpers.test.js - verifies notification parsing and display policies.

"use strict";

const assert = require("node:assert/strict");
const { createRegistry, loadModule } = require("../../../../Helpers/QmlJavaScript");
const helpers = loadModule("src/Providers/GitHub/JS/GitHubHelpers.js", createRegistry());

// Token length bounds, counting the ghp_ prefix. GitHubHelpers.js keeps the same bounds private, so the test declares its own.
const CLASSIC_TOKEN_MINIMUM_LENGTH = 40;
const CLASSIC_TOKEN_MAXIMUM_LENGTH = 255;
// The body is the part after the ghp_ prefix; these are the shortest and longest valid bodies.
const CLASSIC_TOKEN_BODY_MINIMUM_LENGTH = CLASSIC_TOKEN_MINIMUM_LENGTH - "ghp_".length;
const CLASSIC_TOKEN_BODY_MAXIMUM_LENGTH = CLASSIC_TOKEN_MAXIMUM_LENGTH - "ghp_".length;
// Length of a bare hexadecimal legacy token, which has no prefix.
const LEGACY_TOKEN_HEX_LENGTH = 40;
// Number of "B1_" segments that make a valid mixed-case classic token body.
const MIXED_CASE_TOKEN_SEGMENT_REPEATS = 12;
// Body length of a fine-grained token, which the classic-token check must reject.
const FINE_GRAINED_TOKEN_BODY_LENGTH = 82;

for (const token of [
    "",
    "  ",
    "ghp_" + "a".repeat(CLASSIC_TOKEN_BODY_MINIMUM_LENGTH),
    " ghp_" + "B1_".repeat(MIXED_CASE_TOKEN_SEGMENT_REPEATS) + "\n",
    "ghp_" + "a".repeat(CLASSIC_TOKEN_BODY_MAXIMUM_LENGTH),
    "abcdef0123".repeat(LEGACY_TOKEN_HEX_LENGTH / "abcdef0123".length)
])
    assert.equal(helpers.validateTokenFormat(token), "");
for (const token of [
    "ghp_" + "a".repeat(CLASSIC_TOKEN_BODY_MINIMUM_LENGTH - 1),
    "ghp_" + "a".repeat(CLASSIC_TOKEN_BODY_MAXIMUM_LENGTH + 1)
])
    assert.match(
        helpers.validateTokenFormat(token),
        new RegExp("between " + CLASSIC_TOKEN_MINIMUM_LENGTH + " and " + CLASSIC_TOKEN_MAXIMUM_LENGTH)
    );
for (const token of [
    "github_pat_" + "a".repeat(FINE_GRAINED_TOKEN_BODY_LENGTH),
    "gho_" + "a".repeat(CLASSIC_TOKEN_BODY_MINIMUM_LENGTH),
    "GHP_" + "a".repeat(CLASSIC_TOKEN_BODY_MINIMUM_LENGTH),
    "not-a-token".replaceAll("-", "_")
])
    assert.match(helpers.validateTokenFormat(token), /classic personal access token/);
for (const character of [" ", "\n", "\r", "\t", "\u0000", "é", '"', "'", ";", "$", "\\", "-"])
    assert.match(
        helpers.validateTokenFormat("ghp_" + "a".repeat(CLASSIC_TOKEN_BODY_MINIMUM_LENGTH - 1) + character + "a"),
        /ASCII letters/
    );

const makeNotification = (id, updatedAt, options = {}) => ({
    id,
    unread: options.unread === undefined ? true : options.unread,
    reason: options.reason || "mention",
    updated_at: updatedAt,
    subject: {
        type: options.type || "PullRequest",
        title: options.title || "Change title",
        url: options.subjectUrl || `https://api.github.com/repos/owner/repo/pulls/${id}`
    },
    repository: {
        full_name: "owner/repo",
        html_url: "https://github.com/owner/repo",
        owner: { login: "owner", avatar_url: "https://avatars.githubusercontent.com/u/1" }
    }
});

assert.equal(helpers.isSafeGitHubLogin("renovate[bot]"), true);
assert.equal(helpers.isSafeGitHubLogin("../outside"), false);
assert.equal(helpers.isSafeGitHubApiUrl("https://api.github.com/repos/o/r/pulls/42?per_page=100"), true);
assert.equal(helpers.isSafeGitHubApiUrl("https://api.github.com.evil.test/repos/o/r/issues/42"), false);
assert.equal(helpers.isSafeGitHubApiUrl("https://api.github.com/repos/o/../private"), false);
assert.equal(helpers.isSafeGitHubApiUrl("https://api.github.com/repos/o/r/pulls/42?x=%0A"), false);
assert.equal(helpers.isSafeGitHubApiUrl("https://api.github.com/repos/o/r/pulls/42?x=%ZZ"), false);
assert.equal(helpers.isAllowedAvatarUrl("https://avatars.githubusercontent.com/u/123?v=4"), true);
assert.equal(helpers.isAllowedAvatarUrl("https://github.com/apps/copilot.png?size=128"), true);
assert.equal(helpers.isAllowedAvatarUrl("https://avatars.evil.test/u/123"), false);
assert.equal(helpers.isAllowedAvatarUrl("https://avatars.githubusercontent.com/../secret"), false);
assert.equal(helpers.isSafeGitHubWebUrl("https://github.com/o/r/pull/1"), true);
assert.equal(helpers.isSafeGitHubWebUrl("https://github.com.evil.test/o/r"), false);
assert.equal(helpers.isSafeGitHubWebUrl("https://github.com/o/../secret"), false);
const parsed = helpers.parseMessagesPayload(
    JSON.stringify([
        makeNotification("old", "2026-01-01T00:00:00Z"),
        makeNotification("new", "2026-01-03T00:00:00Z", { unread: false })
    ])
);
assert.equal(parsed.unreadCount, 1);
assert.deepEqual(
    Array.from(parsed.items, (item) => item.threadId),
    ["old", "new"]
);
assert.equal(parsed.items[0].webUrl, "https://github.com/owner/repo/pull/old");
assert.throws(
    () => helpers.parseMessagesPayload("{"),
    (error) => error.name === "PluginError" && /invalid JSON/i.test(error.userMessage)
);

const splitToken = "PAGE_BOUNDARY";
const allFirstPage = JSON.stringify([makeNotification("thread-8", "2026-01-08T00:00:00Z")]);
const allSecondPage = JSON.stringify([makeNotification("thread-7", "2026-01-07T00:00:00Z")]);
const participatingFirstPage = JSON.stringify([makeNotification("thread-7", "2026-01-07T00:00:00Z")]);
const participatingSecondPage = "[]";
const segmented = [allFirstPage, allSecondPage, participatingFirstPage, participatingSecondPage].join(
    `\n${splitToken}\n`
);
const merged = helpers.parseMessagesWithParticipationSegments(segmented, splitToken, 2);
assert.equal(merged.items.length, 2);
assert.equal(merged.items.find((item) => item.threadId === "thread-7").participated, true);
assert.equal(merged.items.find((item) => item.threadId === "thread-8").participated, false);
assert.throws(
    () => helpers.parseMessagesWithParticipationSegments(allFirstPage, splitToken, 1),
    (error) => error.name === "PluginError" && error.retryable && /incomplete/i.test(error.userMessage)
);

assert.equal(helpers.subjectDisplayLabel("CheckSuite"), "Workflow");
assert.equal(helpers.subjectDisplayLabel("PullRequest"), "PR");
assert.equal(
    helpers.subjectReferenceNumber("CheckSuite", "https://api.github.com/repos/o/r/actions/runs/3113", ""),
    "3113"
);
assert.equal(helpers.reasonLabel("review_requested"), "Review Requested");
assert.equal(helpers.resolveWebUrl(null), "https://github.com/notifications");

console.log("GitHubHelpers behavior tests passed");
