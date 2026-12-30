// AutoMarkRules.test.js - verifies the age calculation, the repository conditions, the per-message options and their operators, and the consistency checks.

"use strict";

const assert = require("node:assert/strict");
const { createRegistry, loadModule } = require("../../../../../Helpers/QmlJavaScript");

const registry = createRegistry();
const rules = loadModule("src/Plugin/JS/Helpers/Inbox/AutoMarkRules.js", registry);
const pluginJsConstants = loadModule("src/Plugin/JS/Helpers/PluginJsConstants.js", registry);
const problem = loadModule("src/Plugin/JS/Contracts/Automation/AutoMarkProblem.js", registry);
const action = loadModule("src/Plugin/JS/Contracts/Automation/AutoMarkAction.js", registry);
const operator = loadModule("src/Plugin/JS/Contracts/Automation/AutoMarkOperator.js", registry);

// Shared time values; the reference instant is fixed so every age in these tests is exact.
const DAY_MS = pluginJsConstants.millisecondsPerDay;
const REFERENCE_ISO = "2026-06-15T12:00:00.000Z";
const REFERENCE_MS = Date.parse(REFERENCE_ISO);
const ONE_MS = 1;
const HALF_DAY_MS = DAY_MS / 2;
const TWO_DAYS = 2;
// The age condition triggers a repository with a message older than this many days.
const TRIGGER_AGE_DAYS = 5;
// The age option marks messages older than this many days; it differs from the trigger so the tests tell them apart.
const SCOPE_AGE_DAYS = 7;
// The first option marks messages after this many of the newest ones.
const FIRST_KEPT = 5;
// The count condition triggers a repository with more messages than this.
const COUNT_ABOVE = 10;
// A small count that the short repositories of the tests exceed.
const SMALL_COUNT_ABOVE = 3;
// Message totals of the test repositories, chosen around the counts and positions above.
const SEVEN_MESSAGES = 7;
const SIX_MESSAGES = 6;
const TWO_MESSAGES = 2;
const OLD_DAYS = 9;
const FOUR_MESSAGES = 4;
const INVALID_ACTION = "unread";
const INVALID_OPERATOR = "sometimes";
const REPOSITORY_ONE = "owner/one";
const REPOSITORY_TWO = "owner/two";

// Build a message whose update time is the given number of milliseconds before the reference instant.
function messageAged(threadId, repository, ageMs, unread) {
    return {
        threadId,
        repository,
        unread,
        updatedAt: new Date(REFERENCE_MS - ageMs).toISOString()
    };
}

// Build a message whose update time is the given number of days before the reference instant.
function messageAgedDays(threadId, repository, days, unread) {
    return messageAged(threadId, repository, days * DAY_MS, unread);
}

// Build a policy from the defaults the settings use, with the overrides applied on top: both conditions and both options on, joined with or.
function policyWith(overrides) {
    return rules.createPolicy(
        Object.assign(
            {
                enabled: true,
                triggerAgeEnabled: true,
                triggerAgeDays: TRIGGER_AGE_DAYS,
                triggerCountEnabled: true,
                triggerCountAbove: COUNT_ABOVE,
                triggerMatch: operator.Or,
                scopeAgeEnabled: true,
                scopeAgeDays: SCOPE_AGE_DAYS,
                scopeFirstEnabled: true,
                scopeFirstCount: FIRST_KEPT,
                scopeMatch: operator.Or,
                action: action.Done
            },
            overrides
        )
    );
}

// Copy plain values out of the module realm so assertions compare plain data.
const clean = (value) => JSON.parse(JSON.stringify(value));
const threadIdsOf = (messages) => clean(messages.map((message) => message.threadId));

// Age calculation: the elapsed time is measured in milliseconds from the update time to the reference instant.
{
    const exactlyFiveDays = messageAgedDays("exact", REPOSITORY_ONE, TRIGGER_AGE_DAYS, false);
    assert.equal(rules.ageMilliseconds(exactlyFiveDays, REFERENCE_MS), TRIGGER_AGE_DAYS * DAY_MS);
    assert.equal(rules.messageTimestampMs(exactlyFiveDays), REFERENCE_MS - TRIGGER_AGE_DAYS * DAY_MS);
    assert.equal(rules.ageMilliseconds({ updatedAt: REFERENCE_ISO }, REFERENCE_MS), 0);
    // A future update time gives a negative age, so it is never older than any limit.
    assert.equal(rules.ageMilliseconds({ updatedAt: "2026-06-16T12:00:00.000Z" }, REFERENCE_MS), -DAY_MS);
    // A stored millisecond timestamp takes precedence over the text timestamp.
    assert.equal(
        rules.messageTimestampMs({ updatedAtMs: REFERENCE_MS - TWO_DAYS * DAY_MS, updatedAt: REFERENCE_ISO }),
        REFERENCE_MS - TWO_DAYS * DAY_MS
    );
    // A zero stored timestamp is unusable, so the text timestamp is used instead.
    assert.equal(rules.messageTimestampMs({ updatedAtMs: 0, updatedAt: REFERENCE_ISO }), REFERENCE_MS);
    assert.ok(isNaN(rules.messageTimestampMs({ updatedAt: "not a date" })));
    assert.ok(isNaN(rules.messageTimestampMs({})));
    assert.ok(isNaN(rules.messageTimestampMs(null)));
    assert.ok(isNaN(rules.ageMilliseconds({ updatedAt: "not a date" }, REFERENCE_MS)));
}

// Older than N days: the limit is strict, so a message exactly at the limit is not older than it.
{
    const atLimit = messageAgedDays("at", REPOSITORY_ONE, TRIGGER_AGE_DAYS, false);
    assert.equal(rules.isOlderThanDays(atLimit, TRIGGER_AGE_DAYS, REFERENCE_MS), false);
    const justOver = messageAged("over", REPOSITORY_ONE, TRIGGER_AGE_DAYS * DAY_MS + ONE_MS, false);
    assert.equal(rules.isOlderThanDays(justOver, TRIGGER_AGE_DAYS, REFERENCE_MS), true);
    const justUnder = messageAged("under", REPOSITORY_ONE, TRIGGER_AGE_DAYS * DAY_MS - ONE_MS, false);
    assert.equal(rules.isOlderThanDays(justUnder, TRIGGER_AGE_DAYS, REFERENCE_MS), false);
    // Sub-day ages count in fractions of a day, so four and a half days is not older than five days.
    const halfDayShort = messageAged("short", REPOSITORY_ONE, TRIGGER_AGE_DAYS * DAY_MS - HALF_DAY_MS, false);
    assert.equal(rules.isOlderThanDays(halfDayShort, TRIGGER_AGE_DAYS, REFERENCE_MS), false);
    // A message with no usable timestamp is never older, so it is never selected by age.
    assert.equal(rules.isOlderThanDays({ threadId: "none" }, TRIGGER_AGE_DAYS, REFERENCE_MS), false);
    assert.equal(rules.isOlderThanDays({ updatedAt: "bad" }, 0, REFERENCE_MS), false);
}

// Policy values: unknown actions and operators fall back to done and or, and only the exact enabled flag turns a policy on.
{
    const defaults = rules.createPolicy({});
    assert.equal(defaults.enabled, false);
    assert.equal(defaults.action, action.Done);
    assert.equal(defaults.triggerMatch, operator.Or);
    assert.equal(defaults.scopeMatch, operator.Or);
    assert.equal(rules.createPolicy({ action: INVALID_ACTION }).action, action.Done);
    assert.equal(rules.createPolicy({ action: action.Read }).action, action.Read);
    assert.equal(rules.createPolicy({ triggerMatch: operator.And }).triggerMatch, operator.And);
    assert.equal(rules.createPolicy({ scopeMatch: INVALID_OPERATOR }).scopeMatch, operator.Or);
    assert.equal(rules.createPolicy({ enabled: "yes" }).enabled, false);
    assert.equal(rules.createPolicy(undefined).enabled, false);
}

// Consistency: a disabled policy has no problems; an enabled one needs a condition and an option.
{
    assert.deepEqual(
        clean(
            rules.validatePolicy(policyWith({ enabled: false, triggerAgeEnabled: false, triggerCountEnabled: false }))
        ),
        []
    );
    assert.deepEqual(
        clean(rules.validatePolicy(policyWith({ triggerAgeEnabled: false, triggerCountEnabled: false }))),
        [problem.NoTrigger]
    );
    assert.deepEqual(clean(rules.validatePolicy(policyWith({ scopeAgeEnabled: false, scopeFirstEnabled: false }))), [
        problem.NoScope
    ]);
    assert.deepEqual(
        clean(
            rules.validatePolicy(
                policyWith({
                    triggerAgeEnabled: false,
                    triggerCountEnabled: false,
                    scopeAgeEnabled: false,
                    scopeFirstEnabled: false
                })
            )
        ),
        [problem.NoTrigger, problem.NoScope]
    );
    assert.deepEqual(clean(rules.validatePolicy(policyWith({}))), []);
}

// Repository conditions: the age condition needs one message older than its days, the count condition needs more messages than its count.
{
    const oldOnly = [
        messageAgedDays("old", REPOSITORY_ONE, OLD_DAYS, true),
        messageAgedDays("new", REPOSITORY_ONE, 1, true)
    ];
    assert.equal(rules.isRepositoryTriggered(oldOnly, policyWith({ triggerCountEnabled: false }), REFERENCE_MS), true);
    assert.equal(rules.isRepositoryTriggered(oldOnly, policyWith({ triggerAgeEnabled: false }), REFERENCE_MS), false);
    // The count condition is strict: a repository of exactly the count is not triggered by it.
    const atCount = [];
    for (let index = 0; index < SMALL_COUNT_ABOVE; index++)
        atCount.push(messageAgedDays("c" + index, REPOSITORY_ONE, 1, true));
    assert.equal(
        rules.isRepositoryTriggered(
            atCount,
            policyWith({ triggerAgeEnabled: false, triggerCountAbove: SMALL_COUNT_ABOVE }),
            REFERENCE_MS
        ),
        false
    );
    atCount.push(messageAgedDays("c3", REPOSITORY_ONE, 1, true));
    assert.equal(
        rules.isRepositoryTriggered(
            atCount,
            policyWith({ triggerAgeEnabled: false, triggerCountAbove: SMALL_COUNT_ABOVE }),
            REFERENCE_MS
        ),
        true
    );
    // And needs both conditions; Or needs one of them.
    assert.equal(
        rules.isRepositoryTriggered(
            oldOnly,
            policyWith({ triggerMatch: operator.And, triggerCountAbove: SMALL_COUNT_ABOVE }),
            REFERENCE_MS
        ),
        false
    );
    assert.equal(
        rules.isRepositoryTriggered(
            oldOnly,
            policyWith({ triggerMatch: operator.Or, triggerCountAbove: SMALL_COUNT_ABOVE }),
            REFERENCE_MS
        ),
        true
    );
}

// Age option: a message is marked when it is older than the scope days, and only that message; fresh messages of the same repository stay.
{
    const repository = [
        messageAgedDays("old", REPOSITORY_ONE, OLD_DAYS, true),
        messageAgedDays("fresh", REPOSITORY_ONE, 1, true),
        messageAgedDays("fresher", REPOSITORY_ONE, TWO_DAYS, true)
    ];
    const marks = rules.planAutoMarks(repository, policyWith({ scopeFirstEnabled: false }), REFERENCE_MS);
    assert.deepEqual(threadIdsOf(marks), ["old"]);
}

// The age option is strict: a message exactly at the scope days is not marked, one millisecond older is.
{
    const atLimit = [
        messageAgedDays("at", REPOSITORY_ONE, SCOPE_AGE_DAYS, true),
        messageAgedDays("trigger", REPOSITORY_ONE, OLD_DAYS, true)
    ];
    assert.deepEqual(
        threadIdsOf(rules.planAutoMarks(atLimit, policyWith({ scopeFirstEnabled: false }), REFERENCE_MS)),
        ["trigger"]
    );
    const justOver = [messageAged("over", REPOSITORY_ONE, SCOPE_AGE_DAYS * DAY_MS + ONE_MS, true)];
    assert.deepEqual(
        threadIdsOf(rules.planAutoMarks(justOver, policyWith({ scopeFirstEnabled: false }), REFERENCE_MS)),
        ["over"]
    );
}

// First option: a message is marked when it comes after the first messages of its repository, newest first, whatever the order of the list.
{
    const sevenFresh = [];
    for (let index = 0; index < SEVEN_MESSAGES; index++)
        sevenFresh.push(messageAgedDays("d" + (index + 1), REPOSITORY_ONE, index + 1, true));
    // The list is given in reverse, so it is not the newest-first order the rule uses.
    const shuffled = sevenFresh.slice().reverse();
    const marks = rules.planAutoMarks(
        shuffled,
        policyWith({ triggerAgeEnabled: false, triggerCountAbove: SMALL_COUNT_ABOVE, scopeAgeEnabled: false }),
        REFERENCE_MS
    );
    // Newest first the messages are d1..d7; the first five are kept, so d6 and d7 are marked.
    assert.deepEqual(threadIdsOf(marks), ["d6", "d7"]);
}

// The first count is an exact position: the message at the count is marked, the one before it is kept.
{
    const sixFresh = [];
    for (let index = 0; index < SIX_MESSAGES; index++)
        sixFresh.push(messageAgedDays("s" + (index + 1), REPOSITORY_ONE, index + 1, true));
    const marks = rules.planAutoMarks(
        sixFresh,
        policyWith({ triggerAgeEnabled: false, triggerCountAbove: SMALL_COUNT_ABOVE, scopeAgeEnabled: false }),
        REFERENCE_MS
    );
    assert.deepEqual(threadIdsOf(marks), ["s6"]);
}

// Or: a message is marked when it is old or beyond the first messages. Here s6 is beyond the first messages and s9 is both old and beyond them, with s8 fresh in between.
{
    const repository = [];
    for (let index = 0; index < FOUR_MESSAGES + TWO_MESSAGES + 1; index++)
        repository.push(messageAgedDays("f" + (index + 1), REPOSITORY_ONE, index + 1, true));
    // Replace the last of the fresh messages with an old one, so it sits beyond the first count and is old.
    repository[repository.length - 1] = messageAgedDays("old", REPOSITORY_ONE, OLD_DAYS, true);
    const orMarks = rules.planAutoMarks(repository, policyWith({ triggerCountAbove: SMALL_COUNT_ABOVE }), REFERENCE_MS);
    assert.deepEqual(threadIdsOf(orMarks), ["f6", "old"]);
}

// And: a message is marked only when it is old and beyond the first messages, so the fresh message beyond them is kept.
{
    const repository = [];
    for (let index = 0; index < SIX_MESSAGES + 1; index++)
        repository.push(messageAgedDays("f" + (index + 1), REPOSITORY_ONE, index + 1, true));
    repository[repository.length - 1] = messageAgedDays("old", REPOSITORY_ONE, OLD_DAYS, true);
    const andMarks = rules.planAutoMarks(
        repository,
        policyWith({ scopeMatch: operator.And, triggerCountAbove: SMALL_COUNT_ABOVE }),
        REFERENCE_MS
    );
    assert.deepEqual(threadIdsOf(andMarks), ["old"]);
    // The same messages under Or mark the fresh message beyond the first messages as well.
    const orMarks = rules.planAutoMarks(
        repository,
        policyWith({ scopeMatch: operator.Or, triggerCountAbove: SMALL_COUNT_ABOVE }),
        REFERENCE_MS
    );
    assert.deepEqual(threadIdsOf(orMarks), ["f6", "old"]);
}

// A repository that is not triggered keeps all its messages, even old ones.
{
    const untriggered = [
        messageAgedDays("quiet", REPOSITORY_ONE, 1, true),
        messageAgedDays("also", REPOSITORY_ONE, 2, true)
    ];
    assert.deepEqual(
        threadIdsOf(
            rules.planAutoMarks(
                untriggered,
                policyWith({ triggerAgeEnabled: false, triggerCountAbove: SMALL_COUNT_ABOVE }),
                REFERENCE_MS
            )
        ),
        []
    );
}

// Triggering is per repository: an old message in one repository does not mark another repository's messages.
{
    const mixed = [
        messageAgedDays("oldA", REPOSITORY_ONE, OLD_DAYS, true),
        messageAgedDays("freshB", REPOSITORY_TWO, 1, true),
        messageAgedDays("freshB2", REPOSITORY_TWO, 2, true)
    ];
    assert.deepEqual(threadIdsOf(rules.planAutoMarks(mixed, policyWith({ scopeFirstEnabled: false }), REFERENCE_MS)), [
        "oldA"
    ]);
}

// Read marks only unread messages; Done marks every selected message, read or not.
{
    const repository = [
        messageAgedDays("read", REPOSITORY_ONE, OLD_DAYS, false),
        messageAgedDays("unread", REPOSITORY_ONE, OLD_DAYS, true)
    ];
    assert.deepEqual(
        threadIdsOf(
            rules.planAutoMarks(repository, policyWith({ action: action.Read, scopeFirstEnabled: false }), REFERENCE_MS)
        ),
        ["unread"]
    );
    assert.deepEqual(
        threadIdsOf(
            rules.planAutoMarks(repository, policyWith({ action: action.Done, scopeFirstEnabled: false }), REFERENCE_MS)
        ),
        ["read", "unread"]
    );
}

// A message without a usable timestamp is never older, and it sorts after every dated message, so it counts toward the position last.
{
    const undated = [
        messageAgedDays("dated", REPOSITORY_ONE, 1, true),
        { threadId: "undated", repository: REPOSITORY_ONE, unread: true, updatedAt: "bad" }
    ];
    assert.deepEqual(
        threadIdsOf(
            rules.planAutoMarks(
                undated,
                policyWith({
                    scopeAgeEnabled: false,
                    triggerAgeEnabled: false,
                    triggerCountAbove: 1,
                    scopeFirstCount: 1
                }),
                REFERENCE_MS
            )
        ),
        ["undated"]
    );
    assert.deepEqual(
        threadIdsOf(rules.planAutoMarks(undated, policyWith({ scopeFirstEnabled: false }), REFERENCE_MS)),
        []
    );
}

// Messages without a repository share one group, so they are triggered and marked together.
{
    const ungrouped = [messageAgedDays("u1", "", OLD_DAYS, true), messageAgedDays("u2", "", 1, true)];
    assert.deepEqual(
        threadIdsOf(rules.planAutoMarks(ungrouped, policyWith({ scopeFirstEnabled: false }), REFERENCE_MS)),
        ["u1"]
    );
}

// Disabled and inconsistent policies mark nothing, even where the rules would otherwise select a message.
{
    const repository = [
        messageAgedDays("old", REPOSITORY_ONE, OLD_DAYS, true),
        messageAgedDays("new", REPOSITORY_ONE, 1, true)
    ];
    assert.deepEqual(threadIdsOf(rules.planAutoMarks(repository, policyWith({ enabled: false }), REFERENCE_MS)), []);
    assert.deepEqual(
        threadIdsOf(
            rules.planAutoMarks(
                repository,
                policyWith({ triggerAgeEnabled: false, triggerCountEnabled: false }),
                REFERENCE_MS
            )
        ),
        []
    );
    assert.deepEqual(
        threadIdsOf(
            rules.planAutoMarks(
                repository,
                policyWith({ scopeAgeEnabled: false, scopeFirstEnabled: false }),
                REFERENCE_MS
            )
        ),
        []
    );
    assert.deepEqual(threadIdsOf(rules.planAutoMarks([], policyWith({}), REFERENCE_MS)), []);
}

console.log("AutoMarkRules tests passed");
