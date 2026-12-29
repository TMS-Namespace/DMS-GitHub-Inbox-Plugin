// GroupingRules.js - filters, sorts and groups inbox messages for the popup, and tracks which groups are expanded.
// Pure rules: callers pass messages, filters, limits and the default expansion key, and receive new plain values.

.pragma library

.import "../Display/CalendarTime.js" as CalendarTime
.import "../../Contracts/Inbox/DateBucket.js" as DateBucket
.import "../../Contracts/Inbox/FilterChoice.js" as FilterChoice
.import "../PluginJsConstants.js" as PluginJsConstants

// Date buckets in display order; the labels are the popup's group titles.
var DATE_GROUP_DEFINITIONS = [
    { key: DateBucket.Today, label: "Today" },
    { key: DateBucket.Yesterday, label: "Yesterday" },
    { key: DateBucket.TwoDaysAgo, label: "Two days ago" },
    { key: DateBucket.ThisWeek, label: "This week" },
    { key: DateBucket.PreviousWeek, label: "Previous week" },
    { key: DateBucket.TwoWeeksAgo, label: "Two weeks ago" },
    { key: DateBucket.ThisMonth, label: "This month" },
    { key: DateBucket.PreviousMonth, label: "Previous month" },
    { key: DateBucket.ThisYear, label: "This Year" },
    { key: DateBucket.PreviousYear, label: "Previous Year" },
    { key: DateBucket.Older, label: "Older" }
];

// Keep the messages that pass the read and participation filters, in their original order.
function filterMessages(messages, readFilter, participationFilter) {
    var result = [];
    var source = messages || [];
    for (var index = 0; index < source.length; index++) {
        var item = source[index];
        var participated = !!item.participated;
        if (readFilter === FilterChoice.Yes && item.unread) continue;
        if (readFilter === FilterChoice.No && !item.unread) continue;
        if (participationFilter === FilterChoice.Yes && !participated) continue;
        if (participationFilter === FilterChoice.No && participated) continue;
        result.push(item);
    }
    return result;
}

// Return the UTC activity time of a message in milliseconds, or 0 when none is known.
function activityTime(item) {
    return item.updatedAtMs || Date.parse(item.updatedAt || "") || 0;
}

// Return a copy sorted newest first, so the caller's array is never reordered.
function sortByActivityDescending(items) {
    var copy = items.slice();
    copy.sort(function (left, right) {
        return activityTime(right) - activityTime(left);
    });
    return copy;
}

// Filter the messages and sort the result newest first; this is what every grouping mode shows.
function visibleMessages(messages, readFilter, participationFilter) {
    return sortByActivityDescending(filterMessages(messages, readFilter, participationFilter));
}

// Create one repository group with independent arrays, so groups never share state.
function createRepositoryGroup(repository) {
    return {
        key: repository,
        label: repository,
        repository: repository,
        unreadCount: 0,
        repoOwnerLogin: "",
        repoAvatarUrl: "",
        items: [],
        allItems: []
    };
}

// Group messages by repository in first-appearance order; rows are limited, but every message is counted.
function groupByRepository(items, groupItemLimit) {
    var groupsByRepository = {};
    var repositoryOrder = [];
    for (var index = 0; index < items.length; index++) {
        var item = items[index];
        var repository = item.repository || PluginJsConstants.unknownRepositoryLabel;
        if (!groupsByRepository[repository]) {
            groupsByRepository[repository] = createRepositoryGroup(repository);
            repositoryOrder.push(repository);
        }
        var group = groupsByRepository[repository];
        if (!group.repoAvatarUrl) {
            group.repoOwnerLogin = item.repositoryOwnerLogin || "";
            group.repoAvatarUrl = item.repositoryOwnerAvatarUrl || "";
        }
        group.allItems.push(item);
        if (item.unread) group.unreadCount++;
        if (group.items.length >= groupItemLimit) continue;
        group.items.push(item);
    }
    var result = [];
    for (var repositoryIndex = 0; repositoryIndex < repositoryOrder.length; repositoryIndex++)
        result.push(groupsByRepository[repositoryOrder[repositoryIndex]]);
    return result;
}

// Choose the date bucket of a message relative to the reference time, using UTC calendar boundaries.
function dateBucketKey(item, referenceMs) {
    var timestamp = item.updatedAtMs || Date.parse(item.updatedAt || "");
    if (!timestamp) return DateBucket.Older;
    var current = Number(referenceMs);
    if (!isFinite(current) || current <= 0) current = Date.now();
    return CalendarTime.bucketForTimestamp(timestamp, current);
}

// Group messages into the date buckets that contain at least one message, in display order.
function groupByDate(items, groupItemLimit, referenceMs) {
    var groupsByKey = {};
    for (var definitionIndex = 0; definitionIndex < DATE_GROUP_DEFINITIONS.length; definitionIndex++) {
        var definition = DATE_GROUP_DEFINITIONS[definitionIndex];
        groupsByKey[definition.key] = {
            key: definition.key,
            label: definition.label,
            unreadCount: 0,
            items: [],
            allItems: []
        };
    }
    for (var messageIndex = 0; messageIndex < items.length; messageIndex++) {
        var message = items[messageIndex];
        var group = groupsByKey[dateBucketKey(message, referenceMs)] || groupsByKey[DateBucket.Older];
        group.allItems.push(message);
        if (message.unread) group.unreadCount++;
        if (group.items.length < groupItemLimit) group.items.push(message);
    }
    var result = [];
    for (var resultIndex = 0; resultIndex < DATE_GROUP_DEFINITIONS.length; resultIndex++) {
        var resultGroup = groupsByKey[DATE_GROUP_DEFINITIONS[resultIndex].key];
        if (resultGroup.allItems.length > 0) result.push(resultGroup);
    }
    return result;
}

// Return a complete expansion state that always contains the default key.
function normalizeExpandedState(state, defaultKey) {
    var next = {};
    var source = state || {};
    for (var key in source) next[key] = source[key];
    if (next[defaultKey] === undefined) next[defaultKey] = true;
    return next;
}

// Groups without an explicit choice follow the default, which is expanded unless it was set to false.
function isDefaultExpanded(expandedGroups, defaultKey) {
    return expandedGroups[defaultKey] !== false;
}

// Honor an explicit group choice before falling back to the default.
function isGroupExpanded(expandedGroups, groupKey, defaultKey) {
    if (expandedGroups.hasOwnProperty(groupKey)) return expandedGroups[groupKey] !== false;
    return isDefaultExpanded(expandedGroups, defaultKey);
}

// Return the state with one group toggled; a choice equal to the default is removed, not stored.
function toggledExpandedState(expandedGroups, groupKey, defaultKey) {
    var nextState = normalizeExpandedState(expandedGroups, defaultKey);
    var defaultState = isDefaultExpanded(nextState, defaultKey);
    var nextValue = !isGroupExpanded(expandedGroups, groupKey, defaultKey);
    if (nextValue === defaultState) delete nextState[groupKey];
    else nextState[groupKey] = nextValue;
    return normalizeExpandedState(nextState, defaultKey);
}

// Return the state that expands every group at once.
function expandAllState(defaultKey) {
    var state = {};
    state[defaultKey] = true;
    return state;
}

// Return the state that collapses every group at once.
function collapseAllState(defaultKey) {
    var state = {};
    state[defaultKey] = false;
    return state;
}
