// InboxOperationRules.test.js - verifies thread selection and immutable inbox action results.

"use strict";

const assert = require("node:assert/strict");
const { createRegistry, loadModule } = require("../../../../../Helpers/QmlJavaScript");

const rules = loadModule("src/Plugin/JS/Helpers/Inbox/InboxOperationRules.js", createRegistry());
const messages = [
    { threadId: "a", repository: "one", unread: true },
    { threadId: "b", repository: "one", unread: false },
    { threadId: "c", repository: "two", unread: true }
];
const clean = (value) => JSON.parse(JSON.stringify(value));
const apply = (action, thread, repository, ids) =>
    clean(
        rules.applyMessageAction(
            rules.createOperation({
                actionType: action,
                threadId: thread || "",
                repositoryFullName: repository || "",
                threadIds: ids || []
            }),
            messages
        )
    );

assert.deepEqual(clean(rules.collectThreadIds([messages[0], messages[0], null, messages[1], messages[2]], true)), [
    "a",
    "c"
]);
assert.deepEqual(clean(rules.collectThreadIds(messages, false)), ["a", "b", "c"]);
assert.deepEqual(
    apply("all_read").items.map((item) => item.unread),
    [false, false, false]
);
assert.deepEqual(
    apply("repo_read", "", "one").items.map((item) => item.unread),
    [false, false, true]
);
assert.deepEqual(
    apply("threads_read", "", "", ["c"]).items.map((item) => item.unread),
    [true, false, false]
);
assert.deepEqual(
    apply("thread_read_pending", "a").items.map((item) => item.unread),
    [false, false, true]
);
assert.deepEqual(
    apply("repo_done", "", "one", ["a", "c"]).items.map((item) => item.threadId),
    ["b", "c"]
);
assert.deepEqual(
    apply("threads_done", "", "", ["a", "c"]).items.map((item) => item.threadId),
    ["b"]
);
assert.deepEqual(
    apply("thread_done", "b").items.map((item) => item.threadId),
    ["a", "c"]
);
assert.deepEqual(
    messages.map((item) => item.unread),
    [true, false, true]
);
assert.equal(apply("thread_read", "a").unreadChanged, true);

// An operation copies its four fields unchanged, and unknown keys are dropped.
assert.deepEqual(
    clean(
        rules.createOperation({
            actionType: "repo_done",
            threadId: "a",
            repositoryFullName: "one",
            threadIds: ["a"],
            extra: 1
        })
    ),
    { actionType: "repo_done", threadId: "a", repositoryFullName: "one", threadIds: ["a"] }
);

// A confirmed Done removes only its thread, and the same list comes back when that thread is not in it.
const listedBefore = messages.length;
assert.deepEqual(clean(rules.withoutThread(messages, "b").map((item) => item.threadId)), ["a", "c"]);
assert.equal(
    rules.withoutThread(messages, "missing"),
    messages,
    "a thread that is not listed leaves the list as it was"
);
assert.equal(rules.withoutThread(messages, ""), messages, "an empty thread ID removes nothing");
assert.equal(messages.length, listedBefore, "removal does not change the caller's list");

console.log("Inbox operation rule checks passed");
