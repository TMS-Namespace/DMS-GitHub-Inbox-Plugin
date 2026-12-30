// GroupingRules.test.js - filtering, grouping and expansion rules shared by the repository and date popup modes.

"use strict";

const assert = require("node:assert/strict");
const { createRegistry, loadModule } = require("../../../../../Helpers/QmlJavaScript");
const rules = loadModule("src/Plugin/JS/Helpers/Inbox/GroupingRules.js", createRegistry());

// Sample update times in milliseconds: the newest, middle and oldest message in the fixture.
const NEWEST_UPDATED_AT_MS = 300;
const MIDDLE_UPDATED_AT_MS = 200;
const OLDEST_UPDATED_AT_MS = 100;
// Number of messages shown per group in the row list, while the count still includes all of them.
const GROUP_ITEM_LIMIT_SAMPLE = 5;

// Module results come from their own JavaScript realm, so copy them into this one before comparing.
function threadIds(list) {
    return Array.from(list, (item) => item.threadId);
}

const defaultKey = "__default__";
const messages = [
    {
        threadId: "a",
        repository: "o/one",
        unread: true,
        participated: true,
        updatedAtMs: OLDEST_UPDATED_AT_MS,
        repositoryOwnerLogin: "o"
    },
    {
        threadId: "b",
        repository: "o/two",
        unread: false,
        participated: false,
        updatedAtMs: NEWEST_UPDATED_AT_MS
    },
    {
        threadId: "c",
        repository: "o/one",
        unread: true,
        participated: false,
        updatedAtMs: MIDDLE_UPDATED_AT_MS
    }
];

// The read filter "yes" shows read messages and "no" shows unread ones; the visible list is newest first.
assert.deepEqual(threadIds(rules.filterMessages(messages, "yes", "both")), ["b"]);
assert.deepEqual(threadIds(rules.filterMessages(messages, "no", "yes")), ["a"]);
assert.deepEqual(threadIds(rules.visibleMessages(messages, "both", "both")), ["b", "c", "a"]);
assert.deepEqual(threadIds(messages), ["a", "b", "c"], "the caller's array must not be reordered");

// Repository groups keep every message in the count but only the limit in the rows.
const repositories = Array.from(rules.groupByRepository(rules.visibleMessages(messages, "both", "both"), 1));
assert.deepEqual(
    repositories.map((group) => group.repository),
    ["o/two", "o/one"]
);
assert.equal(repositories[1].allItems.length, 2);
assert.equal(repositories[1].items.length, 1);
assert.equal(repositories[1].unreadCount, 2);
assert.equal(repositories[1].repoAvatarUrl, "");
// Repository groups carry the same key and label fields as date groups, so one list view can render both.
assert.equal(repositories[1].key, "o/one");
assert.equal(repositories[1].label, "o/one");

// Date groups appear in display order, and only buckets with messages are returned.
const reference = Date.parse("2026-10-22T12:00:00Z");
const dated = [
    { threadId: "today", updatedAt: "2026-10-22T08:00:00Z", unread: true },
    { threadId: "old", updatedAt: "2020-01-01T00:00:00Z", unread: false }
];
const dateGroups = Array.from(rules.groupByDate(dated, GROUP_ITEM_LIMIT_SAMPLE, reference));
assert.deepEqual(
    dateGroups.map((group) => group.key),
    ["today", "older"]
);
assert.equal(dateGroups[0].label, "Today");
assert.equal(dateGroups[0].unreadCount, 1);

// Expansion: a toggle back to the default removes the stored choice; expand and collapse all replace the state.
const expandedDefault = rules.normalizeExpandedState({}, defaultKey);
assert.equal(rules.isGroupExpanded(expandedDefault, "o/one", defaultKey), true);
const collapsed = rules.toggledExpandedState(expandedDefault, "o/one", defaultKey);
assert.equal(collapsed[defaultKey], true);
assert.equal(collapsed["o/one"], false);
assert.equal(rules.isGroupExpanded(collapsed, "o/one", defaultKey), false);
const restored = rules.toggledExpandedState(collapsed, "o/one", defaultKey);
assert.equal(Object.prototype.hasOwnProperty.call(restored, "o/one"), false);
assert.equal(rules.collapseAllState(defaultKey)[defaultKey], false);
assert.equal(rules.isGroupExpanded(rules.collapseAllState(defaultKey), "any", defaultKey), false);
assert.equal(rules.isGroupExpanded(rules.expandAllState(defaultKey), "any", defaultKey), true);

console.log("Grouping rule tests passed");
