// RequestContracts.js - named builders for the plain request objects that the author and inbox services pass between
// their functions. Each builder fills in the defaults, so a caller passes one object instead of a long parameter list.

.pragma library

// Build the request for one subject's author details, with the defaults the author worker expects.
function createFetchRequest(source) {
    return {
        threadId: source.threadId,
        subjectApiUrl: source.subjectApiUrl,
        subjectType: source.subjectType || "",
        updatedAt: source.updatedAt || "",
        automaticPrefetch: !!source.automaticPrefetch,
        fallbackAuthor: source.fallbackAuthor || null,
        subjectTitle: source.subjectTitle || ""
    };
}

// Build the request for a list of endpoint URLs of one thread, with the defaults the author worker expects.
function createUrlRequest(source) {
    return {
        threadId: source.threadId,
        urls: source.urls,
        updatedAt: source.updatedAt || "",
        automaticPrefetch: !!source.automaticPrefetch,
        fallbackAuthor: source.fallbackAuthor || null,
        subjectTitle: source.subjectTitle || "",
        subjectType: source.subjectType || "",
        reason: source.reason || ""
    };
}

// Build the outcome of one finished author process: its generation, exit code, output and timing.
function createRequestOutcome(source) {
    return {
        generation: source.generation,
        exitCode: source.exitCode,
        buffer: source.buffer,
        bufferBytes: source.bufferBytes,
        startedAt: source.startedAt
    };
}

// Collect the incoming items, the existing messages and the avatar context that the cached message merge reads.
function createMergeRequest(source) {
    return {
        items: source.items,
        existingMessages: source.existingMessages,
        authorsByThread: source.authorsByThread,
        cacheCoordinator: source.cacheCoordinator,
        cacheInitialized: source.cacheInitialized
    };
}
