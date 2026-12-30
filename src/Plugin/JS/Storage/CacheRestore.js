// CacheRestore.js - pure decisions that turn a parsed cache into runtime state: avatar paths, URL repairs, validation results and damaged-cache wording.
// Plain data in, plain data out. The cache service applies these results and owns the logging, timers and process calls.

.pragma library
.import "./CacheSerialization.js" as CacheSerialization
.import "../Helpers/Cache/CacheStateRules.js" as CacheStateRules

// Build the login-to-local-URL map from persisted avatar records, keeping only records that resolve to a file.
function buildRestoredAvatarPaths(avatarMap, cacheDirectory, avatarSubdirectory) {
    let records = avatarMap || {};
    let paths = {};
    for (let login in records) {
        let localUrl = CacheSerialization.avatarLocalUrl(records[login], cacheDirectory, avatarSubdirectory);
        if (localUrl) paths[login] = localUrl;
    }
    return paths;
}

// Split the validator output (one invalid login per line) into a set of unique, trimmed logins.
function parseInvalidLogins(output) {
    let lines = output ? output.split("\n") : [];
    let invalid = {};
    for (let lineIndex = 0; lineIndex < lines.length; lineIndex++) {
        let login = lines[lineIndex].trim();
        if (login) invalid[login] = true;
    }
    return invalid;
}

// Decide the avatar map after the validator runs. On first load only valid files are kept; on a refresh
// the invalid files are dropped from the current map. Returns the next map, the logins to download again,
// and whether any login was dropped.
function planAvatarValidation(output, isInitializing, validationPaths, currentPaths) {
    let invalid = parseInvalidLogins(output);
    let nextPaths = isInitializing ? {} : CacheStateRules.copyMap(currentPaths);
    if (isInitializing) {
        for (let validLogin in validationPaths) {
            if (!CacheStateRules.hasOwnKey(invalid, validLogin)) nextPaths[validLogin] = validationPaths[validLogin];
        }
    }
    let redownloadLogins = [];
    for (let login in invalid) {
        let isKnown = isInitializing
            ? CacheStateRules.hasOwnKey(validationPaths, login)
            : CacheStateRules.hasOwnKey(nextPaths, login);
        if (!isKnown) continue;

        delete nextPaths[login];
        redownloadLogins.push(login);
    }
    return {
        nextPaths: nextPaths,
        redownloadLogins: redownloadLogins,
        changed: redownloadLogins.length > 0
    };
}

// Plan replacing restored remote avatar URLs with validated local paths, matched by login, for the
// repository owner of each message and for each author record. Only the updates are returned; the
// cache service applies them in place so that the existing object identities are kept.
function planResourceUrlRepairs(messages, authorsByThread, localPaths) {
    let paths = localPaths || {};
    let messageList = messages || [];
    let messageRepairs = [];
    let authorRepairs = [];
    for (let messageIndex = 0; messageIndex < messageList.length; messageIndex++) {
        let message = messageList[messageIndex];
        if (!message) continue;

        let ownerLogin = String(message.repositoryOwnerLogin || "").trim();
        let ownerLocalUrl = ownerLogin ? CacheStateRules.ownValue(paths, ownerLogin) || "" : "";
        if (ownerLocalUrl && message.repositoryOwnerAvatarUrl !== ownerLocalUrl)
            messageRepairs.push({ index: messageIndex, avatarUrl: ownerLocalUrl });
    }
    for (let threadId in authorsByThread) {
        let authors = authorsByThread[threadId] || [];
        for (let authorIndex = 0; authorIndex < authors.length; authorIndex++) {
            let author = authors[authorIndex];
            if (!author) continue;

            let login = String(author.login || "").trim();
            let localUrl = login ? CacheStateRules.ownValue(paths, login) || "" : "";
            if (localUrl && author.avatarUrl !== localUrl)
                authorRepairs.push({ threadId: threadId, index: authorIndex, avatarUrl: localUrl });
        }
    }
    return {
        messageRepairs: messageRepairs,
        authorRepairs: authorRepairs
    };
}

// Build the worker request that asks the parser to decode cache text, tagged with a sequence number.
function buildParseCacheRequest(sequence, text, expectedVersion) {
    return {
        action: "parseCache",
        seq: sequence,
        text: text,
        expectedVersion: expectedVersion
    };
}

// Build the path that a damaged cache file is preserved under: the cache file path plus the backup time.
function buildDamagedCacheBackupPath(cacheFilePath, timestampMs) {
    return cacheFilePath + ".damaged-" + timestampMs;
}

// Word the outcome of the damaged-cache backup for the user. The result says whether the original file was
// preserved, so the caller can keep cache writes disabled when it was not. A successful backup appends the
// backup path to the message.
function describeDamagedCacheBackup(exitCode, message, backupPath) {
    let succeeded = exitCode === 0;
    let text = message;
    if (!succeeded)
        text += " The original cache could not be backed up; cache writes are disabled until it is cleared.";
    else text += " The original file was preserved as " + backupPath;
    return {
        succeeded: succeeded,
        message: text
    };
}
