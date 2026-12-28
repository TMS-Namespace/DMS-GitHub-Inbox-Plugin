// InboxOperationRules.js - pure thread selection and message transformations for inbox actions.

.pragma library

// Build a membership map from nonempty thread IDs.
function threadIdSet(threadIds) {
    var result = {};
    var ids = threadIds || [];
    for (var index = 0; index < ids.length; index++) {
        if (ids[index]) result[ids[index]] = true;
    }
    return result;
}

// Select each thread once, optionally restricting the result to unread messages.
function collectThreadIds(messages, unreadOnly) {
    var result = [];
    var seen = {};
    var items = messages || [];
    for (var index = 0; index < items.length; index++) {
        var item = items[index];
        if (!item || !item.threadId || seen[item.threadId] || (unreadOnly && !item.unread)) continue;
        seen[item.threadId] = true;
        result.push(item.threadId);
    }
    return result;
}

// Copy a message before changing its read state.
function withUnread(item, unread) {
    var copy = {};
    for (var key in item) copy[key] = item[key];
    copy.unread = unread;
    return copy;
}

// Apply a successful or optimistic action without mutating the caller's messages.
function applyMessageAction(actionType, threadId, repositoryFullName, messages, threadIds) {
    var selected = threadIdSet(threadIds);
    var updated = [];
    for (var index = 0; index < messages.length; index++) {
        var item = messages[index];
        if (
            actionType === "repo_done" &&
            item.repository === repositoryFullName &&
            item.threadId &&
            selected[item.threadId]
        )
            continue;
        if (actionType === "threads_done" && item.threadId && selected[item.threadId]) continue;
        if (actionType === "thread_done" && item.threadId === threadId) continue;
        if (
            actionType === "all_read" ||
            (actionType === "repo_read" && item.repository === repositoryFullName) ||
            (actionType === "threads_read" && item.threadId && selected[item.threadId])
        ) {
            updated.push(withUnread(item, false));
        } else if (actionType === "thread_unread" && item.threadId === threadId) {
            updated.push(withUnread(item, true));
        } else if (
            actionType !== "repo_done" &&
            actionType !== "threads_done" &&
            actionType !== "thread_done" &&
            actionType !== "all_read" &&
            actionType !== "repo_read" &&
            actionType !== "threads_read" &&
            actionType !== "thread_unread" &&
            item.threadId === threadId
        ) {
            updated.push(withUnread(item, false));
        } else {
            updated.push(item);
        }
    }
    return { items: updated, unreadChanged: true };
}
