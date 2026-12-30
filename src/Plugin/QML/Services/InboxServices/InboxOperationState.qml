// InboxOperationState.qml - owns optimistic read and Done snapshots while their requests are pending.
import "../../../JS/Contracts/Inbox/InboxOperationKind.js" as InboxOperationKind
import "../../../JS/Helpers/Inbox/InboxOperationRules.js" as InboxOperationRules
import QtQuick

QtObject {
    id: state

    property var pendingDoneMessagesByThread: ({
    })
    property var pendingDoneThreadState: ({
    })
    property var pendingReadMessagesByThread: ({
    })

    // Deduplicate optimistic Done identities until their remote mutations finish.
    function _addPendingDoneThreadIds(threadIds) {
        let pendingCopy = _cloneMap(pendingDoneThreadState);
        let changed = false;
        let threadIdList = threadIds || [];
        for (let index = 0; index < threadIdList.length; index++) {
            let threadId = threadIdList[index];
            if (!threadId || pendingCopy[threadId])
                continue;

            pendingCopy[threadId] = true;
            changed = true;
        }
        if (changed)
            pendingDoneThreadState = pendingCopy;

    }

    // Copy a message before an optimistic mutation changes its visible fields.
    function _cloneItem(item) {
        let copy = {
        };
        for (let key in item) copy[key] = item[key]
        return copy;
    }

    // Replace map identity so QML bindings can observe an update.
    function _cloneMap(source) {
        let copy = {
        };
        for (let key in source) copy[key] = source[key]
        return copy;
    }

    // Return a message copy with its unread flag cleared.
    function _markAsReadItem(item) {
        let copy = _cloneItem(item);
        copy.unread = false;
        return copy;
    }

    // Forget a saved rollback copy after the thread's Done request settles.
    function _removePendingDoneMessage(threadId) {
        if (!threadId || !pendingDoneMessagesByThread[threadId])
            return ;

        let next = _cloneMap(pendingDoneMessagesByThread);
        delete next[threadId];
        pendingDoneMessagesByThread = next;
    }

    // Forget a saved rollback copy after the thread's read request settles.
    function _removePendingReadMessage(threadId) {
        if (!threadId || !pendingReadMessagesByThread[threadId])
            return ;

        let next = _cloneMap(pendingReadMessagesByThread);
        delete next[threadId];
        pendingReadMessagesByThread = next;
    }

    // Reinsert the saved message after a failed Done request unless it is already present.
    function _restorePendingDoneMessage(threadId, messages) {
        let stored = pendingDoneMessagesByThread[threadId];
        _removePendingDoneMessage(threadId);
        if (!stored)
            return {
            "items": messages,
            "unreadChanged": false
        };

        let source = messages || [];
        for (let index = 0; index < source.length; index++) {
            if (source[index] && source[index].threadId === threadId)
                return {
                "items": messages,
                "unreadChanged": false
            };

        }
        let restored = source.slice(0);
        restored.push(stored);
        restored.sort(function(left, right) {
            let leftTime = left.updatedAtMs || 0;
            let rightTime = right.updatedAtMs || 0;
            return rightTime - leftTime;
        });
        return {
            "items": restored,
            "unreadChanged": true
        };
    }

    // Mark a thread unread again after a failed read request if a rollback copy was saved.
    function _restorePendingReadMessage(threadId, messages) {
        let stored = pendingReadMessagesByThread[threadId];
        _removePendingReadMessage(threadId);
        if (!stored)
            return {
            "items": messages,
            "unreadChanged": false
        };

        let source = messages || [];
        let updated = [];
        let changed = false;
        for (let index = 0; index < source.length; index++) {
            let item = source[index];
            if (item && item.threadId === threadId) {
                let copy = _cloneItem(item);
                copy.unread = true;
                updated.push(copy);
                changed = true;
            } else {
                updated.push(item);
            }
        }
        return changed ? {
            "items": updated,
            "unreadChanged": true
        } : {
            "items": messages,
            "unreadChanged": false
        };
    }

    // Save message copies before optimistic Done removal so failed requests can restore them.
    function _stashPendingDoneMessages(threadIds, messages) {
        let idSet = InboxOperationRules.threadIdSet(threadIds || []);
        let next = _cloneMap(pendingDoneMessagesByThread);
        let changed = false;
        let items = messages || [];
        for (let index = 0; index < items.length; index++) {
            let item = items[index];
            if (!item || !item.threadId || !idSet[item.threadId] || next[item.threadId])
                continue;

            next[item.threadId] = _cloneItem(item);
            changed = true;
        }
        if (changed)
            pendingDoneMessagesByThread = next;

    }

    // Save unread message copies before optimistic read changes so failed requests can restore them.
    function _stashPendingReadMessages(threadIds, messages) {
        let idSet = InboxOperationRules.threadIdSet(threadIds || []);
        let next = _cloneMap(pendingReadMessagesByThread);
        let changed = false;
        let items = messages || [];
        for (let index = 0; index < items.length; index++) {
            let item = items[index];
            if (!item || !item.threadId || !idSet[item.threadId] || next[item.threadId])
                continue;

            if (!item.unread)
                continue;

            next[item.threadId] = _cloneItem(item);
            changed = true;
        }
        if (changed)
            pendingReadMessagesByThread = next;

    }

    // Keep pending optimistic read flags when fresh messages arrive before requests complete.
    function applyPendingReadState(messages) {
        let hasPending = false;
        for (let pendingId in pendingReadMessagesByThread) {
            hasPending = true;
            break;
        }
        if (!hasPending)
            return messages;

        let source = messages || [];
        let updated = [];
        let changed = false;
        for (let index = 0; index < source.length; index++) {
            let item = source[index];
            if (item && item.threadId && pendingReadMessagesByThread[item.threadId] && item.unread) {
                updated.push(_markAsReadItem(item));
                changed = true;
            } else {
                updated.push(item);
            }
        }
        return changed ? updated : messages;
    }

    /// Apply operation result to a messages list and return updated state. The operation comes from InboxOperationRules.createOperation.
    function applyResult(operation, messages) {
        let actionType = operation.actionType;
        let threadId = operation.threadId;
        let threadIds = operation.threadIds;
        let pendingCopy = _cloneMap(pendingDoneThreadState);
        if (actionType === InboxOperationKind.ThreadDoneSync) {
            if (threadId) {
                delete pendingCopy[threadId];
                pendingDoneThreadState = pendingCopy;
                _removePendingDoneMessage(threadId);
            }
            // The provider accepted the Done request, so the thread leaves the list now; a manual Done has already removed it, and then nothing changes.
            let remaining = InboxOperationRules.withoutThread(messages, threadId);
            return {
                "items": remaining,
                "unreadChanged": remaining !== messages
            };
        }
        if (actionType === InboxOperationKind.ThreadDoneRevert) {
            delete pendingCopy[threadId];
            pendingDoneThreadState = pendingCopy;
            return _restorePendingDoneMessage(threadId, messages);
        }
        if (actionType === InboxOperationKind.ThreadReadSync) {
            _removePendingReadMessage(threadId);
            return {
                "items": messages,
                "unreadChanged": false
            };
        }
        if (actionType === InboxOperationKind.ThreadReadRevert)
            return _restorePendingReadMessage(threadId, messages);

        if (actionType === InboxOperationKind.RepoDone || actionType === InboxOperationKind.ThreadsDone)
            _stashPendingDoneMessages(threadIds, messages);
        else if (actionType === InboxOperationKind.ThreadDone)
            _stashPendingDoneMessages([threadId], messages);
        else if (actionType === InboxOperationKind.ThreadReadPending)
            _stashPendingReadMessages([threadId], messages);
        return InboxOperationRules.applyMessageAction(operation, messages);
    }

    // Clear pending Done IDs and rollback snapshots.
    function reset() {
        pendingDoneThreadState = ({
        });
        pendingDoneMessagesByThread = ({
        });
        pendingReadMessagesByThread = ({
        });
    }

}
