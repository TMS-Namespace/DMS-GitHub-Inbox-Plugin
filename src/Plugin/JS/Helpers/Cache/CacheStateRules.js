// CacheStateRules.js - pure rules for staging, merging and choosing cached author, fetch-time and avatar values.
// Functions take plain objects and return plain data. The cache service applies the results to its own state.

.pragma library

// Report whether a plain map has its own entry for the key, ignoring inherited properties.
function hasOwnKey(source, key) {
    return Object.prototype.hasOwnProperty.call(source || {}, key);
}

// Return the value stored under the key, or undefined when the map has no own entry for it. Logins are map
// keys, so inherited members such as "constructor" must never be read as values.
function ownValue(source, key) {
    return hasOwnKey(source, key) ? source[key] : undefined;
}

// Copy a plain map into a new object, so that QML bindings observe a changed identity.
function copyMap(source) {
    let copy = {};
    for (let key in source) copy[key] = source[key];

    return copy;
}

// Return a copy of the map with one entry set to the value; the source map is not changed.
function copyWithEntry(source, key, value) {
    let next = copyMap(source);
    next[key] = value;
    return next;
}

// Return a copy of the staged fetch-time map with the thread's marker set; an empty marker means none is known.
function withStagedFetchTime(pendingFetchedAt, threadId, updatedAt) {
    return copyWithEntry(pendingFetchedAt, threadId, updatedAt || "");
}

// Stage every changed author list for the thread IDs given. Reports whether there was at least one thread.
function stageChangedAuthors(pendingAuthors, changedAuthorsByThread) {
    let nextPending = copyMap(pendingAuthors);
    let changed = false;
    for (let threadId in changedAuthorsByThread) {
        nextPending[threadId] = changedAuthorsByThread[threadId] || [];
        changed = true;
    }
    return {
        changed: changed,
        nextPending: nextPending
    };
}

// Decide whether an avatar path must be staged: it needs a login and a URL, and must differ from both maps.
function isAvatarPathStageNeeded(savedPaths, pendingPaths, login, localUrl) {
    if (!login || !localUrl) return false;

    if ((ownValue(savedPaths, login) || "") === localUrl || (ownValue(pendingPaths, login) || "") === localUrl)
        return false;

    return true;
}

// Choose the avatar URL to show: a staged local path first, then a saved local path, then the remote URL.
function chooseAvatarUrl(remoteUrl, login, pendingPaths, savedPaths) {
    if (!login || !remoteUrl) return remoteUrl || "";

    let pendingUrl = ownValue(pendingPaths, login);
    if (pendingUrl) return pendingUrl;

    return ownValue(savedPaths, login) || remoteUrl;
}

// Choose the author-fetch marker for a thread: a staged marker wins over the saved one; empty when neither exists.
function chooseFetchTime(threadId, pendingFetchedAt, savedFetchedAt) {
    if (hasOwnKey(pendingFetchedAt, threadId)) return pendingFetchedAt[threadId] || "";

    return savedFetchedAt[threadId] || "";
}

// Report whether a login has a local avatar path, either saved or staged.
function hasAvatarPath(savedPaths, pendingPaths, login) {
    return hasOwnKey(savedPaths, login) || hasOwnKey(pendingPaths, login);
}

// Return a new map that keeps only the entries whose thread ID is in the keep list.
function retainThreadEntries(source, keepIds) {
    let keep = {};
    for (let index = 0; index < keepIds.length; index++) keep[keepIds[index]] = true;

    let retained = {};
    for (let threadId in source) {
        if (hasOwnKey(keep, threadId)) retained[threadId] = source[threadId];
    }
    return retained;
}

// Accept only a finite, positive time as the cache's remote refresh time.
function isUsableFetchTime(fetchedAt) {
    return Number.isFinite(fetchedAt) && fetchedAt > 0;
}

// Plan how staged author, fetch-time and avatar changes merge into the saved state. Nothing is written here;
// the cache service applies the returned lists and maps to its own state. Avatar paths that already match
// the saved value are not planned again.
function planStagedMerge(pendingAuthors, pendingFetchedAt, pendingAvatars, savedAvatarPaths) {
    let authorWrites = {};
    for (let authorThreadId in pendingAuthors) authorWrites[authorThreadId] = pendingAuthors[authorThreadId] || [];

    let fetchTimeWrites = {};
    let fetchTimeDeletes = [];
    for (let fetchedThreadId in pendingFetchedAt) {
        let fetchedValue = pendingFetchedAt[fetchedThreadId] || "";
        if (fetchedValue) fetchTimeWrites[fetchedThreadId] = fetchedValue;
        else fetchTimeDeletes.push(fetchedThreadId);
    }

    let avatarWrites = {};
    for (let avatarLogin in pendingAvatars) {
        let localUrl = pendingAvatars[avatarLogin] || "";
        if (localUrl && (ownValue(savedAvatarPaths, avatarLogin) || "") !== localUrl)
            avatarWrites[avatarLogin] = localUrl;
    }

    let hasChanges =
        Object.keys(pendingAuthors).length > 0 ||
        Object.keys(pendingFetchedAt).length > 0 ||
        Object.keys(avatarWrites).length > 0;
    return {
        hasChanges: hasChanges,
        authorWrites: authorWrites,
        fetchTimeWrites: fetchTimeWrites,
        fetchTimeDeletes: fetchTimeDeletes,
        avatarWrites: avatarWrites
    };
}
