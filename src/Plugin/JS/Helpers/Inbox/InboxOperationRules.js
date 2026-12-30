// InboxOperationRules.js - pure thread selection and message transformations for inbox actions.

.pragma library

.import "../../Contracts/Inbox/InboxOperationKind.js" as InboxOperationKind

// Build a membership map from nonempty thread IDs.
function threadIdSet(threadIds) {
    var result = {};
    var threadIdList = threadIds || [];
    for (var index = 0; index < threadIdList.length; index++) {
        if (threadIdList[index]) result[threadIdList[index]] = true;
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

// Build the plain action object that the operation state and applyMessageAction read.
function createOperation(source) {
    return {
        actionType: source.actionType,
        threadId: source.threadId,
        repositoryFullName: source.repositoryFullName,
        threadIds: source.threadIds
    };
}

// Return the messages without the given thread once the provider has accepted its Done request; the same list comes back when the thread is not in it.
function withoutThread(messages, threadId) {
    if (!threadId || !messages) return messages;

    var remaining = [];
    for (var index = 0; index < messages.length; index++) {
        if (!messages[index] || messages[index].threadId !== threadId) remaining.push(messages[index]);
    }
    return remaining.length === messages.length ? messages : remaining;
}

// Apply a successful or optimistic action without mutating the caller's messages.
function applyMessageAction(operation, messages) {
    var actionType = operation.actionType;
    var threadId = operation.threadId;
    var repositoryFullName = operation.repositoryFullName;
    var selected = threadIdSet(operation.threadIds);
    var updated = [];
    for (var index = 0; index < messages.length; index++) {
        var item = messages[index];
        if (
            actionType === InboxOperationKind.RepoDone &&
            item.repository === repositoryFullName &&
            item.threadId &&
            selected[item.threadId]
        )
            continue;
        if (actionType === InboxOperationKind.ThreadsDone && item.threadId && selected[item.threadId]) continue;
        if (actionType === InboxOperationKind.ThreadDone && item.threadId === threadId) continue;
        if (
            actionType === InboxOperationKind.AllRead ||
            (actionType === InboxOperationKind.RepoRead && item.repository === repositoryFullName) ||
            (actionType === InboxOperationKind.ThreadsRead && item.threadId && selected[item.threadId])
        ) {
            updated.push(withUnread(item, false));
        } else if (
            actionType !== InboxOperationKind.RepoDone &&
            actionType !== InboxOperationKind.ThreadsDone &&
            actionType !== InboxOperationKind.ThreadDone &&
            actionType !== InboxOperationKind.AllRead &&
            actionType !== InboxOperationKind.RepoRead &&
            actionType !== InboxOperationKind.ThreadsRead &&
            item.threadId === threadId
        ) {
            updated.push(withUnread(item, false));
        } else {
            updated.push(item);
        }
    }
    return { items: updated, unreadChanged: true };
}
