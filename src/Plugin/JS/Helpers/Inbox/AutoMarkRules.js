// AutoMarkRules.js - decides which fetched inbox messages auto-marking marks as read or done.
// Pure rules: callers pass plain messages, plain policy values and the reference time in milliseconds, and receive new plain values.
// Conditions pick the repositories: a repository is triggered by the age condition (one of its messages is older than N days) and/or the count condition (more messages than N), combined with or or and.
// Options pick the messages of a triggered repository: a message is marked when it is older than the age option's days and/or it comes after the first messages of the repository, newest first. The options combine with or or and, per message.

.pragma library

.import "../PluginJsConstants.js" as PluginJsConstants
.import "../../Contracts/Automation/AutoMarkAction.js" as AutoMarkAction
.import "../../Contracts/Automation/AutoMarkOperator.js" as AutoMarkOperator
.import "../../Contracts/Automation/AutoMarkProblem.js" as AutoMarkProblem

// Copy the saved preference values into the plain policy the rules read; an unknown action falls back to done and an unknown operator to or.
function createPolicy(values) {
    var source = values || {};
    return {
        enabled: source.enabled === true,
        triggerAgeEnabled: source.triggerAgeEnabled === true,
        triggerAgeDays: Number(source.triggerAgeDays),
        triggerCountEnabled: source.triggerCountEnabled === true,
        triggerCountAbove: Number(source.triggerCountAbove),
        triggerMatch: AutoMarkOperator.isValid(source.triggerMatch) ? source.triggerMatch : AutoMarkOperator.Or,
        scopeAgeEnabled: source.scopeAgeEnabled === true,
        scopeAgeDays: Number(source.scopeAgeDays),
        scopeFirstEnabled: source.scopeFirstEnabled === true,
        scopeFirstCount: Number(source.scopeFirstCount),
        scopeMatch: AutoMarkOperator.isValid(source.scopeMatch) ? source.scopeMatch : AutoMarkOperator.Or,
        action: AutoMarkAction.isValid(source.action) ? source.action : AutoMarkAction.Done
    };
}

// Return the list of reasons the policy is inconsistent; an empty list means it may run. A disabled policy has no problems.
function validatePolicy(policy) {
    var problems = [];
    if (!policy || !policy.enabled) return problems;

    if (!policy.triggerAgeEnabled && !policy.triggerCountEnabled) problems.push(AutoMarkProblem.NoTrigger);

    if (!policy.scopeAgeEnabled && !policy.scopeFirstEnabled) problems.push(AutoMarkProblem.NoScope);

    return problems;
}

// Return the update time of a message in milliseconds since the epoch, or NaN when the message has no usable timestamp.
function messageTimestampMs(message) {
    if (!message) return NaN;

    var stored = Number(message.updatedAtMs);
    if (isFinite(stored) && stored > 0) return stored;

    return Date.parse(message.updatedAt || "");
}

// Return the elapsed milliseconds between a message's update time and the reference time, or NaN when the timestamp is unusable.
function ageMilliseconds(message, referenceMs) {
    var timestampMs = messageTimestampMs(message);
    if (isNaN(timestampMs)) return NaN;

    return referenceMs - timestampMs;
}

// Report whether a message is strictly older than a number of days; a message without a usable timestamp is never older.
function isOlderThanDays(message, days, referenceMs) {
    var age = ageMilliseconds(message, referenceMs);
    if (isNaN(age)) return false;

    return age > days * PluginJsConstants.millisecondsPerDay;
}

// Order messages newest first by update time; messages without a usable timestamp sort after every dated message.
function compareNewestFirst(left, right) {
    var leftMs = messageTimestampMs(left);
    var rightMs = messageTimestampMs(right);
    var leftDated = !isNaN(leftMs);
    var rightDated = !isNaN(rightMs);
    if (leftDated && rightDated) return rightMs - leftMs;

    if (leftDated) return -1;

    if (rightDated) return 1;

    return 0;
}

// Split the messages into one list per repository, in first-appearance order; messages without a repository share one list.
function groupByRepository(messages) {
    var groupsByKey = new Map();
    var groups = [];
    for (var index = 0; index < messages.length; index++) {
        var message = messages[index];
        if (!message) continue;

        var key = message.repository || "";
        if (!groupsByKey.has(key)) {
            var group = [];
            groupsByKey.set(key, group);
            groups.push(group);
        }
        groupsByKey.get(key).push(message);
    }
    return groups;
}

// Combine the results of the enabled conditions or options: any needs one true result, all needs every result true, and no result never holds.
function combineResults(results, match) {
    if (results.length === 0) return false;

    if (match === AutoMarkOperator.And) {
        for (var index = 0; index < results.length; index++) {
            if (!results[index]) return false;
        }
        return true;
    }

    for (var position = 0; position < results.length; position++) {
        if (results[position]) return true;
    }
    return false;
}

// Report whether any message of a repository is older than the given number of days.
function hasMessageOlderThanDays(group, days, referenceMs) {
    for (var index = 0; index < group.length; index++) {
        if (isOlderThanDays(group[index], days, referenceMs)) return true;
    }
    return false;
}

// Report whether a repository's messages trigger the policy, through the enabled age and count conditions combined with the trigger match.
function isRepositoryTriggered(group, policy, referenceMs) {
    var results = [];
    if (policy.triggerAgeEnabled) results.push(hasMessageOlderThanDays(group, policy.triggerAgeDays, referenceMs));

    if (policy.triggerCountEnabled) results.push(group.length > policy.triggerCountAbove);

    return combineResults(results, policy.triggerMatch);
}

// Report whether a message is in the scope of the policy: the age option and the first option are tested, and combined with the scope match.
// The position counts from zero among the repository's messages, newest first, so the first messages have positions below the first count and the option marks the rest.
function isMessageInScope(message, position, policy, referenceMs) {
    var results = [];
    if (policy.scopeAgeEnabled) results.push(isOlderThanDays(message, policy.scopeAgeDays, referenceMs));

    if (policy.scopeFirstEnabled) results.push(position >= policy.scopeFirstCount);

    return combineResults(results, policy.scopeMatch);
}

// Select the messages that the policy marks: only messages of triggered repositories that are in scope, and only when the policy is enabled and consistent.
// Read marks only unread messages; Done marks every selected message. The count condition counts every message of the repository.
function planAutoMarks(messages, policy, referenceMs) {
    var items = messages || [];
    if (!policy || !policy.enabled || validatePolicy(policy).length > 0) return [];

    var marks = [];
    var groups = groupByRepository(items);
    for (var groupIndex = 0; groupIndex < groups.length; groupIndex++) {
        var group = groups[groupIndex];
        if (!isRepositoryTriggered(group, policy, referenceMs)) continue;

        var newestFirst = group.slice().sort(compareNewestFirst);
        for (var index = 0; index < newestFirst.length; index++) {
            var message = newestFirst[index];
            if (!isMessageInScope(message, index, policy, referenceMs)) continue;

            if (policy.action === AutoMarkAction.Read && !message.unread) continue;

            marks.push(message);
        }
    }
    return marks;
}
