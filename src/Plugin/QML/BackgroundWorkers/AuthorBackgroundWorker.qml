// AuthorBackgroundWorker.qml - Manages author data fetching and queue processing
//
// Handles URL-level deduplication, queue management, provider-built fetches,
// and offloading response parsing to the provider's WorkerScript (via InboxBackgroundWorker).
// The provider builds every request as a command plus stdin, so tokens never appear in process arguments.
pragma ComponentBehavior: Bound

import ".."
import "../../JS/Contracts/RequestContracts.js" as RequestContracts
import QtQuick

Item {
    // bind to inboxBackgroundWorker.sendWorkerMessage
    // -- Signals --------------------------------------------------------------
    // =========================================================================
    //  PUBLIC API
    // =========================================================================
    // =========================================================================
    //  AUTHOR RESULT HANDLING (called from InboxBackgroundWorker signal)
    // =========================================================================
    // =========================================================================
    //  INTERNAL
    // =========================================================================

    id: authorFetcher

    property var activeUrlsByThread: ({
    })
    readonly property var authorTools: ProvidersManager.activeAuthorTools
    // Reference to the current authorsByThread from Widget for merge base
    property var authorsByThreadRef: ({
    })
    property var fetchedAtUpdatedAt: ({
    })
    property var fetchedUrlsByThread: ({
    })
    readonly property bool isBusy: requestsInFlight > 0 || requestQueue.length > 0 || authorPrefetch.isBusy || authorMerges.isBusy
    property bool loadAuthorInfo: true
    property bool prefetchPending: false
    readonly property var providerApi: ProvidersManager.activeApi
    readonly property var providerProperties: ProvidersManager.activeProperties
    property int requestGeneration: 0
    // -- State ----------------------------------------------------------------
    property var requestQueue: []
    property int requestsInFlight: 0
    // -- Configuration --------------------------------------------------------
    property string token: ""
    // -- External dependency: inbox worker provides sendWorkerMessage() --------
    property var workerSendMessage: null

    /// Emitted per-thread when authorFetchedAtUpdatedAt is updated.
    signal authorFetchedAtChanged(string threadId, string updatedAt)
    /// Emitted when a current-generation author request exits unsuccessfully; its URLs stay unfetched and retry later.
    signal authorRequestFailed(int exitCode)
    /// Emitted once per tick with the full merged authorsByThread snapshot,
    /// accumulated avatar-preload authors, and the IDs of changed threads.
    signal authorsMerged(var authorsByThread, var preloadAuthors, var changedThreadIds)
    /// Emitted when expansion URLs are discovered and need enqueueing.
    signal expansionUrlsDiscovered(string threadId, var urls)
    /// Emitted when the prefetch cycle may have completed.
    signal prefetchMaybeComplete()
    /// Emitted when a fetched subject is matched to its concrete web URL.
    signal subjectWebUrlResolved(string threadId, string webUrl, string subjectReference)

    // Copy a thread's URL set before changing its reactive queue membership.
    function _cloneThreadActiveUrlMap(threadId) {
        let source = activeUrlsByThread[threadId] || {
        };
        let copy = {
        };
        for (let url in source) copy[url] = source[url]
        return copy;
    }

    // -- Perf logging helper --------------------------------------------------
    function _perfLog(label) {
        PluginLogger.debug("AuthorBackgroundWorker", label);
    }

    // Cancel author work and clear both completed endpoint history and activity markers.
    function clearAllState() {
        resetState();
        fetchedUrlsByThread = ({
        });
        activeUrlsByThread = ({
        });
        fetchedAtUpdatedAt = ({
        });
    }

    // Include pending merge batches when the cache requests the current author snapshot.
    function cloneAuthorsByThread(authorsByThread) {
        return authorMerges.cloneAuthorsByThread(authorsByThread);
    }

    // Plan subject endpoints and enqueue them when author loading and authentication are available.
    // The fetch request names one subject; its endpoint URLs are built here and queued as one URL request.
    function enqueueAuthorFetch(fetchRequest) {
        if (!loadAuthorInfo || !token || !fetchRequest.threadId || !fetchRequest.subjectApiUrl || typeof fetchRequest.subjectApiUrl !== 'string')
            return ;

        let urls = authorTools.buildAuthorFetchUrls(fetchRequest.subjectApiUrl, fetchRequest.subjectType, !fetchRequest.automaticPrefetch, "");
        enqueueAuthorUrls(RequestContracts.createUrlRequest({
            "threadId": fetchRequest.threadId,
            "urls": urls,
            "updatedAt": fetchRequest.updatedAt,
            "automaticPrefetch": fetchRequest.automaticPrefetch,
            "fallbackAuthor": fetchRequest.fallbackAuthor,
            "subjectTitle": fetchRequest.subjectTitle,
            "subjectType": fetchRequest.subjectType,
            "reason": ""
        }));
    }

    // Deduplicate endpoint requests per thread, cap automatic work and prioritize explicit requests.
    // The URL request comes from RequestContracts.createUrlRequest, so its fields already have defaults.
    function enqueueAuthorUrls(urlRequest) {
        let profileStart = Date.now();
        let threadId = urlRequest.threadId;
        if (!token || !threadId || !urlRequest.urls || urlRequest.urls.length === 0)
            return ;

        let candidateUrls = filterThreadUnfetchedUrls(threadId, urlRequest.urls);
        if (candidateUrls.length === 0)
            return ;

        let pendingMap = _cloneThreadActiveUrlMap(threadId);
        let nextQueue = requestQueue.slice(0);
        for (let queueIndex = 0; queueIndex < nextQueue.length; queueIndex++) {
            let queueItem = nextQueue[queueIndex];
            if (queueItem.threadId !== threadId)
                continue;

            let pendingUrls = queueItem.urls || [];
            for (let pendingIndex = 0; pendingIndex < pendingUrls.length; pendingIndex++) {
                let pendingKey = authorTools.normalizeApiUrl(pendingUrls[pendingIndex]);
                if (pendingKey)
                    pendingMap[pendingKey] = true;

            }
        }
        let filtered = [];
        for (let index = 0; index < candidateUrls.length; index++) {
            let url = candidateUrls[index];
            let urlKey = authorTools.normalizeApiUrl(url);
            if (!urlKey || pendingMap[urlKey])
                continue;

            pendingMap[urlKey] = true;
            filtered.push(url);
        }
        if (filtered.length === 0)
            return ;

        if (filtered.length > providerProperties.maximumAuthorUrlsPerThreadFetch)
            filtered = filtered.slice(0, providerProperties.maximumAuthorUrlsPerThreadFetch);

        let request = Object.assign({
        }, urlRequest, {
            "urls": filtered
        });
        if (request.automaticPrefetch && nextQueue.length >= PluginConstants.maxAuthorRequestQueueLength)
            return ;

        if (request.automaticPrefetch)
            nextQueue.push(request);
        else
            nextQueue.unshift(request);
        requestQueue = nextQueue;
        profileOperation("enqueueAuthorUrls", profileStart, "thread=" + threadId + " urls=" + filtered.length + " queue=" + requestQueue.length);
        processQueue();
    }

    // Keep valid endpoints that are neither fetched, active nor repeated in this request.
    function filterThreadUnfetchedUrls(threadId, urls) {
        let result = [];
        if (!threadId || !urls || urls.length === 0)
            return result;

        let fetchedMap = fetchedUrlsByThread[threadId] || {
        };
        let activeMap = activeUrlsByThread[threadId] || {
        };
        let seen = {
        };
        for (let index = 0; index < urls.length; index++) {
            let rawUrl = String(urls[index] || "").trim();
            let normalized = authorTools.normalizeApiUrl(rawUrl);
            if (!normalized || fetchedMap[normalized] || activeMap[normalized] || seen[normalized])
                continue;

            seen[normalized] = true;
            result.push(rawUrl);
        }
        return result;
    }

    // Merge only results from the current generation and release their in-flight slot.
    function handleAuthorResult(message) {
        if (message.generation !== requestGeneration)
            return ;

        let threadId = message.threadId || "";
        let updatedAt = message.updatedAt || "";
        if (message.parseError)
            PluginLogger.error("author", "Author details could not be parsed: " + message.parseError);

        let fetchedAuthors = message.authors || [];
        let fallbackAuthor = message.fallbackAuthor || null;
        if (fetchedAuthors.length === 0 && fallbackAuthor)
            fetchedAuthors = [fallbackAuthor];

        fetchedAuthors = providerApi.normalizeAuthorsForSubject(message.subjectType || "", message.reason || "", fetchedAuthors);
        authorMerges.stage(threadId, fetchedAuthors, !!message.automaticPrefetch);
        if (threadId) {
            let fetchedMarker = providerApi.authorFetchedAtValue(updatedAt);
            fetchedAtUpdatedAt[threadId] = fetchedMarker;
            authorFetchedAtChanged(threadId, fetchedMarker);
        }
        if (message.shouldExpand) {
            let expansionRoots = message.expansionUrls || [];
            if (expansionRoots.length > 0) {
                let expansionUrls = [];
                for (let expIdx = 0; expIdx < expansionRoots.length; expIdx++) {
                    let builtUrls = authorTools.buildAuthorFetchUrls(expansionRoots[expIdx], "");
                    for (let urlIdx = 0; urlIdx < builtUrls.length; urlIdx++) expansionUrls.push(builtUrls[urlIdx])
                }
                expansionUrlsDiscovered(threadId, expansionUrls);
            }
        }
        if ((message.subjectWebUrl || message.subjectReference) && threadId)
            subjectWebUrlResolved(threadId, message.subjectWebUrl || "", message.subjectReference || "");

        authorMerges.schedule();
        requestsInFlight = Math.max(0, requestsInFlight - 1);
        prefetchMaybeComplete();
        Qt.callLater(processQueue);
    }

    // Release a completed request and pass successful response text to the parser worker.
    // The outcome comes from RequestContracts.createRequestOutcome and holds the process result.
    function handleRequestFinished(request, requestOutcome) {
        let generation = requestOutcome.generation;
        let exitCode = requestOutcome.exitCode;
        let buffer = requestOutcome.buffer;
        let bufferBytes = requestOutcome.bufferBytes;
        let startedAt = requestOutcome.startedAt;
        if (generation !== requestGeneration)
            return ;

        let threadId = request.threadId || "";
        let requestedUrls = request.urls || [];
        markThreadUrlsInactive(threadId, requestedUrls);
        if (!loadAuthorInfo || exitCode !== 0 || !workerSendMessage) {
            if (loadAuthorInfo && exitCode !== 0) {
                PluginLogger.error("author", "Author request failed with exit code " + exitCode);
                authorRequestFailed(exitCode);
            }
            requestsInFlight = Math.max(0, requestsInFlight - 1);
            prefetchMaybeComplete();
            Qt.callLater(processQueue);
            return ;
        }
        markThreadUrlsFetched(threadId, requestedUrls);
        let parseRequest = Object.assign({
        }, request, {
            "generation": generation,
            "requestedUrls": requestedUrls
        });
        workerSendMessage(providerApi.buildAuthorParseRequest(parseRequest, buffer));
        profileOperation("authorFetchProcess", startedAt, "thread=" + threadId + " bytes=" + bufferBytes + " urls=" + requestedUrls.length + " automatic=" + !!request.automaticPrefetch);
    }

    // Treat optional detail endpoints as covered when each has been fetched or is already active.
    function hasFetchedAuthorDetailsForMessage(item) {
        if (!item || !item.threadId || !providerApi.shouldFetchAuthorDetailsForMessage(item))
            return true;

        let subjectApiUrl = authorTools.resolveSubjectApiUrlForAuthors(item);
        let urls = authorTools.buildAuthorFetchUrls(subjectApiUrl, item.subjectType || "", true, item.reason || "");
        if (urls.length <= 1)
            return true;

        let fetchedMap = fetchedUrlsByThread[item.threadId] || {
        };
        let activeMap = activeUrlsByThread[item.threadId] || {
        };
        for (let index = 1; index < urls.length; index++) {
            let normalized = authorTools.normalizeApiUrl(urls[index]);
            if (normalized && !fetchedMap[normalized] && !activeMap[normalized])
                return false;

        }
        return true;
    }

    // Include delayed prefetch batches and unpublished author merges in the pending-work check.
    function hasPendingPrefetchWork() {
        return authorPrefetch.isBusy || authorMerges.isBusy;
    }

    // Check both active endpoint membership and queued requests for this thread.
    function hasQueuedOrActiveThreadRequest(threadId) {
        if (!threadId)
            return false;

        let activeMap = activeUrlsByThread[threadId] || {
        };
        for (let activeUrl in activeMap) return true
        for (let index = 0; index < requestQueue.length; index++) {
            if (requestQueue[index].threadId === threadId)
                return true;

        }
        return false;
    }

    // Reserve normalized endpoints while a thread's author fetch is active.
    function markThreadUrlsActive(threadId, urls) {
        if (!threadId || !urls || urls.length === 0)
            return ;

        let nextThreadMap = activeUrlsByThread[threadId] || {
        };
        for (let index = 0; index < urls.length; index++) {
            let url = authorTools.normalizeApiUrl(urls[index]);
            if (url)
                nextThreadMap[url] = true;

        }
        activeUrlsByThread[threadId] = nextThreadMap;
    }

    // Record completed endpoints so subsequent requests can skip them.
    function markThreadUrlsFetched(threadId, urls) {
        if (!threadId || !urls || urls.length === 0)
            return ;

        let nextThreadMap = fetchedUrlsByThread[threadId] || {
        };
        for (let index = 0; index < urls.length; index++) {
            let url = authorTools.normalizeApiUrl(urls[index]);
            if (url)
                nextThreadMap[url] = true;

        }
        fetchedUrlsByThread[threadId] = nextThreadMap;
    }

    // Release a thread's completed or failed endpoint reservations and remove empty entries.
    function markThreadUrlsInactive(threadId, urls) {
        if (!threadId || !urls || urls.length === 0)
            return ;

        let nextThreadMap = activeUrlsByThread[threadId] || {
        };
        let changed = false;
        for (let index = 0; index < urls.length; index++) {
            let url = authorTools.normalizeApiUrl(urls[index]);
            if (url && nextThreadMap.hasOwnProperty(url)) {
                delete nextThreadMap[url];
                changed = true;
            }
        }
        if (!changed)
            return ;

        let hasRemaining = false;
        for (let activeUrl in nextThreadMap) {
            hasRemaining = true;
            break;
        }
        if (hasRemaining)
            activeUrlsByThread[threadId] = nextThreadMap;
        else
            delete activeUrlsByThread[threadId];
    }

    // Schedule missing details for messages received during a refresh.
    function prefetchForMessages(items) {
        authorPrefetch.prefetchForMessages(items);
    }

    // Schedule missing details after cached author state is restored.
    function prefetchMissingForMessages(items, authorsByThread) {
        authorPrefetch.prefetchMissingForMessages(items, authorsByThread);
    }

    // Start work only while concurrency slots remain; obsolete callers are discarded first.
    function processQueue() {
        let profileStart = Date.now();
        let startedRequests = 0;
        if (!token || !loadAuthorInfo)
            return ;

        let queue = requestQueue;
        let queueOffset = 0;
        while (requestsInFlight < providerProperties.maximumConcurrentRequests && queueOffset < queue.length) {
            _perfLog("processQueue --- queueLen=" + requestQueue.length + " inFlight=" + requestsInFlight);
            let request = queue[queueOffset];
            queueOffset++;
            let urls = filterThreadUnfetchedUrls(request.threadId, request.urls || []);
            if (urls.length === 0)
                continue;

            markThreadUrlsActive(request.threadId, urls);
            requestsInFlight++;
            startedRequests++;
            let fetchRequest = Object.assign({
            }, request, {
                "urls": urls
            });
            authorRequests.startRequest(fetchRequest, requestGeneration, token);
            ApiCallStats.recordCalls(urls.length);
        }
        if (queueOffset > 0)
            requestQueue = queue.slice(queueOffset);

        profileOperation("processQueue", profileStart, "started=" + startedRequests + " inFlight=" + requestsInFlight + " queue=" + requestQueue.length);
    }

    // Apply the common profiling policy rather than checking development flags locally.
    function profileOperation(label, startMs, details) {
        let duration = Date.now() - startMs;
        PluginLogger.profile("AuthorBackgroundWorker", label, duration, details);
    }

    // Invalidate in-flight results and clear pending requests, prefetch batches and unpublished merges.
    function resetState() {
        requestGeneration = requestGeneration + 1;
        authorPrefetch.reset();
        authorMerges.reset();
        requestQueue = [];
        requestsInFlight = 0;
        activeUrlsByThread = ({
        });
        prefetchPending = false;
    }

    visible: false

    AuthorPrefetchService {
        id: authorPrefetch

        authorWorker: authorFetcher
        loadAuthorInfo: authorFetcher.loadAuthorInfo
        token: authorFetcher.token
        onPrefetchMaybeComplete: authorFetcher.prefetchMaybeComplete()
    }

    AuthorMergeService {
        id: authorMerges

        authorsByThread: authorFetcher.authorsByThreadRef
        onMerged: (authorsByThread, preloadAuthors, changedThreadIds) => {
            return authorFetcher.authorsMerged(authorsByThread, preloadAuthors, changedThreadIds);
        }
    }

    AuthorRequestService {
        id: authorRequests

        providerApi: authorFetcher.providerApi
        onFinished: (request, generation, exitCode, buffer, bufferBytes, startedAt) => {
            return authorFetcher.handleRequestFinished(request, RequestContracts.createRequestOutcome({
                "generation": generation,
                "exitCode": exitCode,
                "buffer": buffer,
                "bufferBytes": bufferBytes,
                "startedAt": startedAt
            }));
        }
    }

}
