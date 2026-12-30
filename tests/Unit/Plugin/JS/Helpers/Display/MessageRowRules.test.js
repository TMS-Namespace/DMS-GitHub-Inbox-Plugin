// MessageRowRules.test.js - verifies the pure decisions of an inbox message row against a fake provider API.

"use strict";

const assert = require("node:assert/strict");
const { createRegistry, loadModule } = require("../../../../../Helpers/QmlJavaScript");
const registry = createRegistry();
const rules = loadModule("src/Plugin/JS/Helpers/Display/MessageRowRules.js", registry);

// Author request stagger values; the product keeps them private to MessageRowRules.js, so the test declares its own copy.
const AUTHOR_REQUEST_BASE_DELAY_MS = 300;
const AUTHOR_REQUEST_SLOT_COUNT = 8;
const AUTHOR_REQUEST_SLOT_MS = 120;

// A fake provider API that accepts only github.com addresses and builds fixed account and repository addresses.
const provider = {
    isAllowedWebUrl(url) {
        return /^https:\/\/github\.com\//.test(url);
    },
    isNotificationThreadWebUrl(url) {
        return url.indexOf("/notifications/") >= 0;
    },
    isAllowedAvatarUrl(url) {
        return /^https:\/\/avatars\.githubusercontent\.com\//.test(url);
    },
    buildAccountWebUrl(login) {
        return login ? "https://github.com/" + login : "";
    },
    buildAccountAvatarUrl(login) {
        return login ? "https://avatars.githubusercontent.com/" + login : "";
    },
    buildContainerWebUrl(repository) {
        return repository ? "https://github.com/" + repository : "";
    }
};

// Author labels prefer the login, then the last segment of the profile address, then "unknown".
assert.equal(rules.authorDisplayName({ login: " octocat " }), "octocat");
assert.equal(rules.authorDisplayName({ login: "", htmlUrl: "https://github.com/app-bot" }), "app-bot");
assert.equal(rules.authorDisplayName({ login: "", htmlUrl: "https://github.com/" }), "unknown");
assert.equal(rules.authorDisplayName({}), "unknown");
assert.equal(rules.authorDisplayName(null), "unknown");

// The subject label gains its reference only when one exists.
assert.equal(rules.joinSubjectLabel("PR", "#42"), "PR #42");
assert.equal(rules.joinSubjectLabel("Release", ""), "Release");

// Only addresses the provider accepts are openable, and a missing provider accepts nothing.
assert.equal(rules.isOpenableWebUrl("https://github.com/owner/repo", provider), true);
assert.equal(rules.isOpenableWebUrl("file:///etc/passwd", provider), false);
assert.equal(rules.isOpenableWebUrl(undefined, provider), false);
assert.equal(rules.isOpenableWebUrl("https://github.com/owner/repo", null), false);

// An author profile keeps a valid profile address and otherwise builds one from the login.
assert.equal(
    rules.authorProfileUrl({ login: "octocat", htmlUrl: "https://github.com/octocat" }, provider),
    "https://github.com/octocat"
);
assert.equal(
    rules.authorProfileUrl({ login: "octocat", htmlUrl: "https://evil.example/octocat" }, provider),
    "https://github.com/octocat"
);
assert.equal(rules.authorProfileUrl({ login: "" }, provider), "");
assert.equal(rules.authorProfileUrl(null, provider), "");

// Local cached avatars are used directly, valid remote avatars are kept, and anything else falls back to the account avatar.
assert.equal(rules.authorAvatarUrl({ avatar_url: "file:///cache/a.png", login: "a" }, provider), "file:///cache/a.png");
assert.equal(
    rules.authorAvatarUrl({ avatarUrl: "https://avatars.githubusercontent.com/b", login: "b" }, provider),
    "https://avatars.githubusercontent.com/b"
);
assert.equal(
    rules.authorAvatarUrl({ avatarUrl: "https://evil.example/c.png", login: "c" }, provider),
    "https://avatars.githubusercontent.com/c"
);
assert.equal(rules.authorAvatarUrl({ login: "" }, provider), "");

// The repository address prefers a valid repository URL, then the address built from its name.
assert.equal(
    rules.repositoryWebUrl({ repositoryUrl: "https://github.com/owner/repo", repository: "other/x" }, provider),
    "https://github.com/owner/repo"
);
assert.equal(
    rules.repositoryWebUrl({ repositoryUrl: "file:///etc", repository: "owner/repo" }, provider),
    "https://github.com/owner/repo"
);
assert.equal(rules.repositoryWebUrl({}, null), "");

// The subject address stays on a valid web address, moves a notification thread link to the repository and
// sends an unresolved release tag link to the releases page.
const pullRequest = { webUrl: "https://github.com/owner/repo/pull/42", repository: "owner/repo" };
assert.equal(rules.subjectWebUrl(pullRequest, provider), "https://github.com/owner/repo/pull/42");
assert.equal(
    rules.subjectWebUrl({ webUrl: "https://github.com/notifications/x", repository: "owner/repo" }, provider),
    "https://github.com/owner/repo"
);
assert.equal(
    rules.subjectWebUrl({ webUrl: "javascript:alert(1)", repository: "owner/repo" }, provider),
    "https://github.com/owner/repo"
);
const unresolvedRelease = {
    webUrl: "https://github.com/owner/repo/releases/tag/v1",
    subjectType: "Release",
    subjectApiUrl: "https://api.github.com/repos/owner/repo/releases/77",
    repository: "owner/repo"
};
assert.equal(rules.subjectWebUrl(unresolvedRelease, provider), "https://github.com/owner/repo/releases");
assert.equal(
    rules.subjectWebUrl(Object.assign({}, unresolvedRelease, { webUrlResolved: true }), provider),
    "https://github.com/owner/repo/releases/tag/v1"
);
assert.equal(
    rules.subjectWebUrl(Object.assign({}, unresolvedRelease, { subjectType: "PullRequest" }), provider),
    "https://github.com/owner/repo/releases/tag/v1"
);

// The repository avatar prefers a local file, then a valid remote address, then the owner's account avatar.
assert.equal(
    rules.repositoryAvatarUrl({ repositoryOwnerAvatarUrl: "file:///cache/owner.png" }, provider),
    "file:///cache/owner.png"
);
assert.equal(
    rules.repositoryAvatarUrl(
        { repositoryOwnerAvatarUrl: "https://avatars.githubusercontent.com/owner", repositoryOwnerLogin: "owner" },
        provider
    ),
    "https://avatars.githubusercontent.com/owner"
);
assert.equal(
    rules.repositoryAvatarUrl(
        { repositoryOwnerAvatarUrl: "https://evil.example/x.png", repositoryOwnerLogin: "owner" },
        provider
    ),
    "https://avatars.githubusercontent.com/owner"
);

// A tooltip lists the cut-off label, the action, and the address only when a click would open it.
assert.equal(rules.linkTooltipText("", "Open web page", "https://example.com/elsewhere", provider), "Open web page");
assert.equal(rules.linkTooltipText("Label", "Open web page", "", provider), "Label\nOpen web page");
assert.equal(
    rules.linkTooltipText("Label", "Open web page", "https://github.com/a", provider),
    "Label\nOpen web page\nhttps://github.com/a"
);
assert.equal(rules.linkTooltipText("", "Open", "https://github.com/a", null), "Open");

// Read-after-open applies only to unread messages that have a thread.
assert.equal(rules.shouldMarkReadAfterOpen(true, "42"), true);
assert.equal(rules.shouldMarkReadAfterOpen(false, "42"), false);
assert.equal(rules.shouldMarkReadAfterOpen(true, ""), false);

// The author request delay is a base delay plus one slot per thread id modulo the slot count.
assert.equal(rules.authorRequestDelayMs("0"), AUTHOR_REQUEST_BASE_DELAY_MS);
assert.equal(rules.authorRequestDelayMs("42"), AUTHOR_REQUEST_BASE_DELAY_MS + 2 * AUTHOR_REQUEST_SLOT_MS);
assert.equal(rules.authorRequestDelayMs("8"), AUTHOR_REQUEST_BASE_DELAY_MS);
assert.equal(
    rules.authorRequestDelayMs(String(AUTHOR_REQUEST_SLOT_COUNT - 1)),
    AUTHOR_REQUEST_BASE_DELAY_MS + (AUTHOR_REQUEST_SLOT_COUNT - 1) * AUTHOR_REQUEST_SLOT_MS
);
assert.equal(rules.authorRequestDelayMs(""), AUTHOR_REQUEST_BASE_DELAY_MS);
assert.equal(rules.authorRequestDelayMs("not-a-number"), AUTHOR_REQUEST_BASE_DELAY_MS);

// A row asks for authors only when it may ask, shows them, has a thread, has none yet and has not asked before.
const needing = { allowed: true, showAuthors: true, alreadySent: false, threadId: "42", authorCount: 0 };
assert.equal(rules.needsAuthorRequest(needing), true);
assert.equal(rules.needsAuthorRequest(Object.assign({}, needing, { allowed: false })), false);
assert.equal(rules.needsAuthorRequest(Object.assign({}, needing, { showAuthors: false })), false);
assert.equal(rules.needsAuthorRequest(Object.assign({}, needing, { alreadySent: true })), false);
assert.equal(rules.needsAuthorRequest(Object.assign({}, needing, { threadId: "" })), false);
assert.equal(rules.needsAuthorRequest(Object.assign({}, needing, { authorCount: 1 })), false);
