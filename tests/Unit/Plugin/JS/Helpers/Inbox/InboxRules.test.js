// InboxRules.test.js - verifies the provider-neutral inbox rules that the host applies to saved settings, avatar queues and counts.

"use strict";

const assert = require("node:assert/strict");
const { createRegistry, loadModule } = require("../../../../../Helpers/QmlJavaScript");
const registry = createRegistry();
const rules = loadModule("src/Plugin/JS/Helpers/Inbox/InboxRules.js", registry);
const github = loadModule("src/Providers/GitHub/JS/GitHubHelpers.js", registry);
const { millisecondsPerSecond, unreadCountDisplayMaximum } = loadModule(
    "src/Plugin/JS/Helpers/PluginJsConstants.js",
    registry
);

// The GitHub declaration supplies the default and minimum poll intervals, which the rules receive as arguments.
const githubDeclaration = loadModule("src/Providers/GitHub/JS/GitHubProviderProperties.js", registry).create(
    loadModule("src/Plugin/JS/Contracts/ProviderProperties.js", registry)
);
const DEFAULT_POLL_SECONDS = githubDeclaration.defaultPollIntervalSeconds;
const MINIMUM_POLL_SECONDS = githubDeclaration.minPollIntervalSeconds;
// A saved poll interval above the minimum, and one below it that must fall back to the default.
const SAVED_POLL_SECONDS = 180;
const BELOW_MINIMUM_POLL_SECONDS = 30;
// A count below the display limit, which is shown as its own digits.
const PLAIN_COUNT_SAMPLE = 7;
// A negative count, which is clamped to zero.
const NEGATIVE_COUNT_SAMPLE = -3;
// Unread and total counts used for the bar label.
const BAR_UNREAD_SAMPLE = 3;
const BAR_TOTAL_SAMPLE = 10;

assert.equal(rules.pluginDataBool("yes", false), true);
assert.equal(rules.pluginDataBool("off", true), false);
assert.equal(rules.pluginDataBool(undefined, true), true);
assert.equal(rules.pluginDataBool("", false), false);

assert.equal(
    rules.pollIntervalMs(String(BELOW_MINIMUM_POLL_SECONDS), DEFAULT_POLL_SECONDS, MINIMUM_POLL_SECONDS),
    DEFAULT_POLL_SECONDS * millisecondsPerSecond
);
assert.equal(
    rules.pollIntervalMs(String(SAVED_POLL_SECONDS), DEFAULT_POLL_SECONDS, MINIMUM_POLL_SECONDS),
    SAVED_POLL_SECONDS * millisecondsPerSecond
);
assert.equal(
    rules.pollIntervalMs(undefined, DEFAULT_POLL_SECONDS, MINIMUM_POLL_SECONDS),
    DEFAULT_POLL_SECONDS * millisecondsPerSecond
);

assert.equal(rules.formatCountValue(PLAIN_COUNT_SAMPLE), "7");
assert.equal(rules.formatCountValue(NEGATIVE_COUNT_SAMPLE), "0");
assert.equal(rules.formatCountValue(unreadCountDisplayMaximum + 1), "999+");
assert.equal(rules.formatBarCount(BAR_UNREAD_SAMPLE, BAR_TOTAL_SAMPLE, false), "3/10");
assert.equal(rules.formatBarCount(BAR_UNREAD_SAMPLE, BAR_TOTAL_SAMPLE, true), "3/7/10");

assert.equal(rules.countUnreadItems([{ unread: true }, { unread: false }, null, { unread: true }]), 2);
assert.equal(rules.countUnreadItems([]), 0);
assert.equal(rules.countUnreadItems(undefined), 0);

// The provider's login and URL validators decide what the queue accepts; the rules only deduplicate and bound it.
const isSafeLogin = (login) => github.isSafeGitHubLogin(login);
const isAllowedAvatarUrl = (url) => github.isAllowedAvatarUrl(url);
const boundedAvatarQueue = rules.appendBoundedAvatarRequests(
    [{ login: "queued", remoteUrl: "https://avatars.githubusercontent.com/u/1" }],
    [
        { login: "queued", remoteUrl: "https://avatars.githubusercontent.com/u/2" },
        { login: "active", remoteUrl: "https://avatars.githubusercontent.com/u/3" },
        { login: "bad/../login", remoteUrl: "https://avatars.githubusercontent.com/u/4" },
        { login: "next", remoteUrl: "https://avatars.githubusercontent.com/u/5" }
    ],
    { active: true },
    2,
    isSafeLogin,
    isAllowedAvatarUrl
);
assert.deepEqual(
    Array.from(boundedAvatarQueue, (request) => request.login),
    ["queued", "next"]
);
assert.equal(
    rules.appendBoundedAvatarRequests(
        [],
        [
            { login: "one", remoteUrl: "https://avatars.githubusercontent.com/u/1" },
            { login: "two", remoteUrl: "https://avatars.githubusercontent.com/u/2" }
        ],
        {},
        1,
        isSafeLogin,
        isAllowedAvatarUrl
    ).length,
    1
);

console.log("Inbox rules tests passed");
