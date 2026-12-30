// InboxMessageState.qml - pure message normalization and reconciliation rules.
pragma ComponentBehavior: Bound

import "."
import ".."
import "../../JS/Helpers/Inbox/InboxRules.js" as InboxRules
import QtQuick

QtObject {
    id: messageState

    property var constants: null
    // The active provider's API, which owns the rules for which participants a subject keeps.
    property var providerApi: null

    // Hydrate a repository avatar without changing unrelated message fields.
    function applyKnownLocalRepositoryAvatar(item, localAvatarsByLogin, cacheCoordinator, cacheInitialized) {
        if (!item)
            return item;

        let login = String(item.repositoryOwnerLogin || "").trim();
        let localAvatarUrl = login ? (localAvatarsByLogin[login] || "") : "";
        if (!localAvatarUrl && login && cacheInitialized) {
            localAvatarUrl = cacheCoordinator.cachedLocalAvatarUrl(login);
            if (localAvatarUrl)
                localAvatarsByLogin[login] = localAvatarUrl;

        }
        if (!localAvatarUrl || localAvatarUrl === item.repositoryOwnerAvatarUrl)
            return item;

        let copy = cloneObject(item);
        copy.repositoryOwnerAvatarUrl = localAvatarUrl;
        return copy;
    }

    // Preserve the default expansion key when copying persisted group state.
    function cloneExpandedState(state) {
        let copy = cloneObject(state || {
        });
        if (copy[constants.expandedStateDefaultKey] === undefined)
            copy[constants.expandedStateDefaultKey] = true;

        return copy;
    }

    // Copy caller-owned data before publishing a reactive replacement.
    function cloneObject(source) {
        let copy = {
        };
        for (let key in source) copy[key] = source[key]
        return copy;
    }

    // Reuse known local resources rather than replacing them with remote URLs.
    function collectKnownLocalAvatars(authorsByThread) {
        let localAvatarsByLogin = {
        };
        for (let threadId in authorsByThread) {
            let authors = authorsByThread[threadId] || [];
            for (let index = 0; index < authors.length; index++) rememberKnownLocalAvatar(localAvatarsByLogin, authors[index].login, authors[index].avatarUrl)
        }
        return localAvatarsByLogin;
    }

    // Hide threads with a pending Done request without altering the source list.
    function filterDoneMessages(items, pendingDone) {
        let filtered = [];
        let source = items || [];
        let doneState = pendingDone || ({
        });
        for (let index = 0; index < source.length; index++) {
            let item = source[index];
            if (item && item.threadId && doneState[item.threadId])
                continue;

            filtered.push(item);
        }
        return filtered;
    }

    // Retain resolved references and local resources when activity timestamps still match.
    // The merge request comes from RequestContracts.createMergeRequest and carries the items, the cached
    // messages and the avatar context.
    function mergeCachedMessageFields(mergeRequest) {
        let existingByThread = {
        };
        let localAvatarsByLogin = collectKnownLocalAvatars(mergeRequest.authorsByThread || ({
        }));
        let cacheCoordinator = mergeRequest.cacheCoordinator;
        let cacheInitialized = mergeRequest.cacheInitialized;
        let existing = mergeRequest.existingMessages || [];
        let incoming = mergeRequest.items || [];
        for (let index = 0; index < existing.length; index++) {
            let item = existing[index];
            if (item && item.threadId) {
                existingByThread[item.threadId] = item;
                rememberKnownLocalAvatar(localAvatarsByLogin, item.repositoryOwnerLogin, item.repositoryOwnerAvatarUrl);
            }
        }
        let merged = [];
        for (let index = 0; index < incoming.length; index++) {
            let item = incoming[index];
            if (!item || !item.threadId) {
                merged.push(item);
                continue;
            }
            let cached = existingByThread[item.threadId];
            if (!cached || (cached.updatedAt || "") !== (item.updatedAt || "")) {
                merged.push(applyKnownLocalRepositoryAvatar(item, localAvatarsByLogin, cacheCoordinator, cacheInitialized));
                continue;
            }
            let copy = item;
            if (cached.webUrlResolved && cached.webUrl && cached.webUrl !== item.webUrl) {
                copy = cloneObject(copy);
                copy.webUrl = cached.webUrl;
                copy.webUrlResolved = true;
            } else if (cached.webUrlResolved && !item.webUrlResolved) {
                copy = cloneObject(copy);
                copy.webUrlResolved = true;
            }
            let cachedSubjectReference = String(cached.subjectReference || "");
            if (cachedSubjectReference && cachedSubjectReference !== (item.subjectReference || "")) {
                copy = cloneObject(copy);
                copy.subjectReference = cachedSubjectReference;
            }
            let cachedAvatarUrl = String(cached.repositoryOwnerAvatarUrl || "");
            if (cachedAvatarUrl.indexOf(PluginConstants.localFileUrlPrefix) === 0 && cachedAvatarUrl !== item.repositoryOwnerAvatarUrl) {
                copy = cloneObject(copy);
                copy.repositoryOwnerAvatarUrl = cachedAvatarUrl;
            }
            merged.push(applyKnownLocalRepositoryAvatar(copy, localAvatarsByLogin, cacheCoordinator, cacheInitialized));
        }
        return merged;
    }

    // Compare user-visible fields before deciding that a refresh can skip rebuilding delegates.
    function messageEquivalent(left, right) {
        if (!left || !right)
            return left === right;

        return (left.threadId || "") === (right.threadId || "") && (!!left.unread === !!right.unread) && (left.reason || "") === (right.reason || "") && (!!left.participated === !!right.participated) && (left.updatedAt || "") === (right.updatedAt || "") && (left.updatedAtMs || 0) === (right.updatedAtMs || 0) && (left.repository || "") === (right.repository || "") && (left.repositoryUrl || "") === (right.repositoryUrl || "") && (left.repositoryOwnerLogin || "") === (right.repositoryOwnerLogin || "") && (left.repositoryOwnerAvatarUrl || "") === (right.repositoryOwnerAvatarUrl || "") && (left.subjectType || "") === (right.subjectType || "") && (left.title || "") === (right.title || "") && (left.subjectApiUrl || "") === (right.subjectApiUrl || "") && (left.subjectReference || "") === (right.subjectReference || "") && (left.webUrl || "") === (right.webUrl || "") && (!!left.webUrlResolved === !!right.webUrlResolved);
    }

    // Use parsed UTC activity time and keep invalid timestamps outside authoritative comparisons.
    function messageUpdatedAtMs(item) {
        if (!item)
            return 0;

        return item.updatedAtMs || Date.parse(item.updatedAt || "") || 0;
    }

    // Require both ordering and field equality before treating message arrays as unchanged.
    function messagesEquivalent(left, right) {
        if (!left || !right || left.length !== right.length)
            return false;

        for (let index = 0; index < left.length; index++) {
            if (!messageEquivalent(left[index], right[index]))
                return false;

        }
        return true;
    }

    // Remove the repository owner from cached participants, then apply the provider's subject rules.
    function normalizeCachedAuthorsForMessage(message, authors) {
        let repositoryOwner = String(message.repositoryOwnerLogin || "").trim().toLowerCase();
        let filtered = [];
        let source = authors || [];
        for (let index = 0; index < source.length; index++) {
            let author = source[index];
            let authorLogin = String((author && author.login) || "").trim().toLowerCase();
            if (authorLogin && authorLogin === repositoryOwner)
                continue;

            filtered.push(author);
        }
        return providerApi.normalizeAuthorsForSubject(message.subjectType || "", message.reason || "", filtered);
    }

    // Find the oldest valid activity timestamp in a message set.
    function oldestMessageUpdatedAtMs(items) {
        let oldest = 0;
        let source = items || [];
        for (let index = 0; index < source.length; index++) {
            let updatedAtMs = messageUpdatedAtMs(source[index]);
            if (updatedAtMs && (oldest === 0 || updatedAtMs < oldest))
                oldest = updatedAtMs;

        }
        return oldest;
    }

    // Compute the unread count from retained messages after reconciliation.
    function recalculateUnread(items) {
        return InboxRules.countUnreadItems(items);
    }

    // Keep only local resources that can be reused by login.
    function rememberKnownLocalAvatar(localAvatarsByLogin, login, avatarUrl) {
        let normalizedLogin = String(login || "").trim();
        let normalizedUrl = String(avatarUrl || "");
        if (normalizedLogin && normalizedUrl.indexOf(PluginConstants.localFileUrlPrefix) === 0)
            localAvatarsByLogin[normalizedLogin] = normalizedUrl;

    }

}
