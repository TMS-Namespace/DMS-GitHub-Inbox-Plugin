// WidgetController.qml - owns one widget instance's inbox services, state and the work that connects them.
//
// The widget composes its views and passes in the host's plugin data, plugin service, popup visibility and worker
// setting. This controller creates the services and reacts to their signals:
//   - InboxFetchService      --- inbox requests, pagination and chunk buffering
//   - AuthorBackgroundWorker --- author data queue, dedup, fetching
//   - InboxOperations        --- mark read/done/unread operations
//   - AvatarPreloader        --- hidden Image warm-up cache
//   - CacheCoordinator       --- disk cache bridge (messages, authors, avatars)
//   - ProvidersManager       --- the active git provider's API, components and declaration
// It never references visual items. Views bind to its data and call its functions.
pragma ComponentBehavior: Bound

import ".."
import "../../JS/Contracts/Inbox/InboxOperationKind.js" as InboxOperationKind
import "../../JS/Contracts/RequestContracts.js" as RequestContracts
import "../../JS/Helpers/Inbox/AutoMarkRules.js" as AutoMarkRules
import "../../JS/Helpers/Inbox/InboxOperationRules.js" as InboxOperationRules
import "../../JS/Helpers/Inbox/InboxRules.js" as InboxRules
import QtQml
import QtQuick

Item {
    // -- Runtime state --------------------------------------------------------
    // -- Services for the views to bind to -------------------------------------
    // -- Inputs supplied by the widget instance -------------------------------
    // -- Services -------------------------------------------------------------
    // -- Timers ---------------------------------------------------------------

    id: controller

    // Interval of the UI-stall probe while diagnostics are off and background work is in flight.
    readonly property int idleUiStallProbeIntervalMs: 5000
    // Delay before the API statistics completion is checked again while background work is still busy.
    readonly property int apiStatsCompletionRetryDelayMs: 250
    property bool _apiStatsCompletionPending: false
    property real _lastUiStallProbeAt: 0
    property real _perfStartMs: 0
    readonly property var authorService: authorFetch
    property alias authorsByThread: inboxEnrichment.authorsByThread
    property string barCountText: unreadCount > 0 ? InboxRules.formatCountValue(unreadCount) : ""
    readonly property var cacheService: cacheCoord
    property alias clearCacheRequestFlag: preferences.clearCacheRequestFlag
    property alias enableNotifications: preferences.enableNotifications
    readonly property var enrichmentService: inboxEnrichment
    property string errorMessage: ""
    property var expandedDateGroupsState: ({
        [PluginConstants.expandedStateDefaultKey]: true
    })
    property var expandedReposState: ({
        [PluginConstants.expandedStateDefaultKey]: true
    })
    readonly property var fetchService: inboxFetch
    property alias groupItemLimit: preferences.groupItemLimit
    property alias groupingMode: preferences.groupingMode
    property var inboxMessages: []
    property bool isRefreshBusy: inboxFetch.isLoading || authorFetch.isBusy || cacheCoord.isDownloadingAvatars
    property real lastUpdated: 0
    property alias loadAuthorInfo: preferences.loadAuthorInfo
    property alias messagesForView: inboxViewState.messagesForView
    readonly property var notificationService: desktopNotifications
    readonly property var operationService: inboxOperations
    property alias participationFilter: preferences.participationFilter
    property var pluginData: ({
    })
    property var pluginService: null
    property alias pollIntervalMs: preferences.pollIntervalMs
    property string popoutDetails: {
        if (secretStore.secretStorageUnavailable)
            return secretStore.statusMessage || PluginConstants.secretServiceUnavailableMessage;

        if (!token)
            return ProvidersManager.activeProperties.setupMessage || PluginConstants.missingTokenMessage;

        if (inboxFetch.isLoading && inboxMessages.length === 0)
            return "Loading messages...";

        if (errorMessage && inboxMessages.length === 0)
            return errorMessage;

        let counts = unreadCount + " unread / " + readCount + " read / " + totalCount + " total";
        return counts;
    }
    property alias popoutHeightPixels: preferences.popoutHeight
    property bool popoutVisible: false
    property alias popupHeightUnits: preferences.popupHeightUnits
    readonly property var preferencesService: preferences
    // Bound to the active provider; writable only so tests can stand in a missing provider. Production never assigns it.
    property var providerApi: ProvidersManager.activeApi
    property url providerIconFallback: ProvidersManager.activeEntry.iconSource
    property url providerIconPrimary: ProvidersManager.activeProperties.iconUrl
    property int readCount: Math.max(0, inboxMessages.length - unreadCount)
    property alias readFilter: preferences.readFilter
    property alias titleLines: preferences.titleLines
    property string token: (secretStore.token || "").trim()
    property int totalCount: inboxMessages.length
    property int unreadCount: 0
    property bool workerScriptsEnabled: true
    // Read-only access for tests that check how the message rules are wired to the provider.
    readonly property alias messageState: inboxMessageState

    // Leave out of the announcement the new messages that auto-marking clears, so a long absence does not notify about each of them.
    function _announceableMessages(newMessages, items) {
        let markedThreadIds = {
        };
        for (let mark of plannedAutoMarks(items)) markedThreadIds[mark.threadId] = true
        return (newMessages || []).filter((message) => {
            return !markedThreadIds[message.threadId];
        });
    }

    // Replace the cached inbox with the fetched threads; the provider is the source of truth.
    function _applyFetchedMessages(items) {
        let nextItems = inboxMessageState.mergeCachedMessageFields(RequestContracts.createMergeRequest({
            "items": items || [],
            "existingMessages": inboxMessages,
            "authorsByThread": authorsByThread,
            "cacheCoordinator": cacheCoord,
            "cacheInitialized": cacheCoord.initialized
        }));
        nextItems = inboxOperations.applyPendingReadState(nextItems);
        nextItems = inboxMessageState.filterDoneMessages(nextItems, inboxOperations.pendingDoneThreadState);
        nextItems.sort((left, right) => {
            return inboxMessageState.messageUpdatedAtMs(right) - inboxMessageState.messageUpdatedAtMs(left);
        });
        let nextUnread = inboxMessageState.recalculateUnread(nextItems);
        let unchanged = nextUnread === unreadCount && inboxMessageState.messagesEquivalent(inboxMessages, nextItems);
        if (unchanged) {
            _clearError();
            lastUpdated = Date.now();
            _persistMessages(lastUpdated);
            PluginLogger.debugElapsed("Widget", _perfStartMs, "_applyFetchedMessages --- unchanged, skipped UI/cache/enrichment");
            return false;
        }
        let newMessages = controller._announceableMessages(desktopNotifications.detectNewMessages(inboxMessages, nextItems), nextItems);
        inboxMessages = nextItems;
        unreadCount = nextUnread;
        inboxViewState.queue(nextItems);
        _clearError();
        lastUpdated = Date.now();
        _persistMessages(lastUpdated);
        desktopNotifications.queue(newMessages);
        return true;
    }

    // Replace affected message and author maps so existing delegates observe new local URLs.
    function _applyLocalAvatarUpdates(updates) {
        let profileStart = Date.now();
        let result = avatarState.applyLocalAvatarUpdates(inboxMessages, messagesForView, authorsByThread, updates);
        if (result.messagesChanged)
            inboxMessages = result.messages;

        if (result.viewMessagesChanged)
            inboxViewState.updateRendered(result.viewMessages);

        if (result.authorsChanged)
            authorsByThread = result.authorsByThread;

        PluginLogger.profile("Widget", "_applyLocalAvatarUpdates", Date.now() - profileStart, "updates=" + Object.keys(updates || {
        }).length + " messagesChanged=" + result.messagesChanged + " authorsChanged=" + result.authorsChanged);
    }

    // Clear user-visible failure state only through the shared error service.
    function _clearError() {
        errorService.clear();
        errorMessage = "";
    }

    // Invalidate runtime work before removing its backing cached records.
    function _clearRuntimeCacheState() {
        inboxMessages = [];
        inboxViewState.reset();
        inboxEnrichment.reset();
        avatarPropagation.reset();
        desktopNotifications.reset();
        _apiStatsCompletionPending = false;
        apiStatsCompletionTimer.stop();
        unreadCount = 0;
        _clearError();
        lastUpdated = 0;
        inboxFetch.cancel();
        authorFetch.clearAllState();
        inboxOperations.resetState();
        avatarPreloaderService.reset();
        authorsByThread = ({
        });
    }

    // Delegate refresh scheduling and active-work policy to its owning coordinator.
    function _fetchInbox(allowWhilePopout) {
        PluginLogger.debugElapsed("Widget", _perfStartMs, "_fetchInbox --- called");
        refreshCoordinator.requestFetch(allowWhilePopout);
        PluginLogger.debugElapsed("Widget", _perfStartMs, "_fetchInbox --- fetch() dispatched");
    }

    // Finish cache maintenance and queued work after the new message state is applied.
    function _finalizeFetchCycle(messagesChanged) {
        if (messagesChanged)
            inboxEnrichment.pruneAuthorCaches(inboxMessages);

        _scheduleApiStatsRefreshComplete();
        // Read and Done requests queued during the fetch, including auto-marked Done requests, were held back by isLoading; start them now that it has ended.
        Qt.callLater(inboxOperations.processPendingReadQueue);
        Qt.callLater(inboxOperations.processPendingDoneQueue);
        inboxFetch.retryIfQueued();
    }

    // Consume the saved clear flag once and reset matching runtime state.
    function _handleClearCacheRequest() {
        let flag = String(pluginData.clearCacheRequested || "").trim().toLowerCase();
        if (flag === "true" || flag === "1")
            _clearRuntimeCacheState();

        cacheCoord.handleClearCacheRequest(pluginData, pluginService);
    }

    // Restore messages and author state before applying the cache-aware refresh schedule.
    function _onCacheReady() {
        if (!token)
            return ;

        let cached = cacheCoord.loadCachedState();
        let cachedMessages = cached.messages || [];
        if (cachedMessages.length > 0) {
            inboxMessages = cachedMessages;
            unreadCount = inboxMessageState.recalculateUnread(cachedMessages);
            inboxViewState.queue(cachedMessages);
            lastUpdated = cached.timestamp;
        }
        inboxEnrichment.hydrateCachedDetails(cachedMessages, cached.authorsByThread || ({
        }), cached.authorFetchedAt || ({
        }));
        refreshCoordinator.restoreSchedule(cached.timestamp, cached.pollIntervalMs);
    }

    // Save the inbox, keeping threads whose Done request the provider has not confirmed yet.
    function _persistMessages(fetchedAt) {
        cacheCoord.updateMessages(inboxMessages.concat(Object.values(inboxOperations.pendingDoneMessagesByThread)), fetchedAt);
    }

    // Record unusually long UI scheduling gaps only when diagnostics are enabled.
    function _probeUiStall() {
        let now = Date.now();
        if (_lastUiStallProbeAt > 0) {
            let gap = now - _lastUiStallProbeAt;
            if (gap >= PluginConstants.uiStallLogThresholdMs) {
                PluginLogger.profile("Widget", "uiStallProbe", gap, "fetchLoading=" + inboxFetch.isLoading + " authorBusy=" + authorFetch.isBusy + " avatarBusy=" + cacheCoord.isDownloadingAvatars + " viewApply=" + inboxViewState.isApplying + " authorQueue=" + authorFetch.requestQueue.length + " authorInFlight=" + authorFetch.requestsInFlight);
                if (gap >= PluginConstants.wakeRefreshRecoveryGapMs)
                    refreshCoordinator.recoverStaleBackgroundWork("wake/stall gap " + gap + "ms", true);

            }
        }
        _lastUiStallProbeAt = now;
    }

    // Keep raw diagnostics behind the error service while exposing only the friendly message.
    function _reportError(scope, userMessage, retryable) {
        errorMessage = errorService.report(scope, userMessage, "", retryable);
    }

    // Defer session completion until all refresh work has settled.
    function _scheduleApiStatsRefreshComplete() {
        _apiStatsCompletionPending = true;
        apiStatsCompletionTimer.restart();
    }

    // Finish queued prefetch accounting only after pending merges and downloads settle.
    function _tryFinalizeAuthorPrefetch() {
        if (!authorFetch.prefetchPending)
            return ;

        if (authorFetch.requestsInFlight > 0 || authorFetch.requestQueue.length > 0)
            return ;

        if (authorFetch.hasPendingPrefetchWork())
            return ;

        if (inboxFetch.isLoading)
            return ;

        inboxEnrichment.pruneAuthorCaches(inboxMessages);
        authorFetch.prefetchPending = false;
        _scheduleApiStatsRefreshComplete();
        Qt.callLater(inboxOperations.processPendingDoneQueue);
        inboxFetch.retryIfQueued();
    }

    // Keep author and avatar time within the current refresh measurement.
    function _tryRecordApiStatsRefreshComplete() {
        if (!_apiStatsCompletionPending)
            return ;

        if (inboxFetch.isLoading || authorFetch.isBusy || cacheCoord.isDownloadingAvatars || inboxEnrichment.backgroundEnrichmentRunning || inboxViewState.isApplying) {
            apiStatsCompletionTimer.restart();
            return ;
        }
        _apiStatsCompletionPending = false;
        if (PluginConstants.apiCallStatsEnabled)
            ApiCallStats.recordRefreshComplete();

        desktopNotifications.flushIfReady(popoutVisible, inboxViewState.isApplying, inboxViewState.pendingCount);
    }

    // Apply resolved subject URLs and human-visible references to matching threads only.
    function _updateMessageSubjectDetails(threadId, webUrl, subjectReference) {
        let nextItems = InboxMessageDetails.withResolvedSubjectDetails(inboxMessages, threadId, webUrl, subjectReference);
        if (nextItems === inboxMessages)
            return ;

        inboxMessages = nextItems;
        inboxViewState.replace(nextItems);
        _persistMessages();
    }

    // The messages the auto-marking policy selects from a list; empty unless the policy is on, consistent and has a token.
    function plannedAutoMarks(messages) {
        if (!token || !preferencesService.autoMarkEnabled || preferencesService.autoMarkProblems.length > 0)
            return [];

        return AutoMarkRules.planAutoMarks(messages, preferencesService.autoMarkPolicy, Date.now());
    }

    // Apply the auto-marking policy to the messages of the latest fetch.
    function applyAutoMarking() {
        let marks = plannedAutoMarks(inboxMessages);
        if (marks.length === 0)
            return ;

        PluginLogger.debug("AutoMark", "marked=" + marks.length + " action=" + preferencesService.autoMarkAction);
        inboxOperations.markThreadsAutomatically(marks, preferencesService.autoMarkAction);
    }

    // Store the date-group expansion state that the popup reports after the user changes it.
    function persistExpandedDateGroups(state) {
        expandedDateGroupsState = inboxMessageState.cloneExpandedState(state);
    }

    // Store the repository expansion state that the popup reports after the user changes it.
    function persistExpandedRepos(state) {
        expandedReposState = inboxMessageState.cloneExpandedState(state);
    }

    // Refresh the inbox now, as the popup's refresh button asks; the coordinator applies the busy-state rules.
    function refreshNow() {
        refreshCoordinator.refreshNow();
    }

    Component.onCompleted: {
        _perfStartMs = Date.now();
        PluginLogger.debugElapsed("Widget", _perfStartMs, "Component.onCompleted --- start");
        if (!providerApi) {
            _reportError("provider", ProvidersManager.loadErrors.join(" ") || "The provider could not be loaded.", false);
            return ;
        }
        _handleClearCacheRequest();
        if (token)
            cacheCoord.initialize();

        PluginLogger.debugElapsed("Widget", _perfStartMs, "Component.onCompleted --- end (cache init requested)");
    }
    onClearCacheRequestFlagChanged: {
        _handleClearCacheRequest();
    }
    onGroupItemLimitChanged: {
        if (token && cacheCoord.initialized)
            _fetchInbox();

    }
    onIsRefreshBusyChanged: refreshCoordinator.noteRefreshBusyChanged(isRefreshBusy)
    onLoadAuthorInfoChanged: {
        authorFetch.resetState();
        if (!loadAuthorInfo) {
            authorsByThread = ({
            });
            authorFetch.clearAllState();
            avatarPreloaderService.reset();
            inboxEnrichment.cancelBackgroundEnrichment();
            return ;
        }
        if (token && inboxMessages.length > 0)
            inboxEnrichment.scheduleBackgroundEnrichment(inboxMessages);

    }
    onPopoutVisibleChanged: {
        if (popoutVisible)
            return ;

        if (!refreshCoordinator.resumeAfterPopoutClose())
            return ;

        Qt.callLater(_fetchInbox);
    }
    onTokenChanged: {
        PluginLogger.debugElapsed("Widget", _perfStartMs, "onTokenChanged --- token=" + (token ? "set" : "empty") + " cacheCoord.initialized=" + cacheCoord.initialized);
        if (!token) {
            inboxMessages = [];
            inboxViewState.reset();
            inboxEnrichment.reset();
            unreadCount = 0;
            _clearError();
            lastUpdated = 0;
            inboxFetch.cancel();
            authorFetch.clearAllState();
            inboxOperations.resetState(false);
            avatarPreloaderService.reset();
            authorsByThread = ({
            });
            expandedReposState = ({
                [PluginConstants.expandedStateDefaultKey]: true
            });
            expandedDateGroupsState = ({
                [PluginConstants.expandedStateDefaultKey]: true
            });
            desktopNotifications.reset();
            return ;
        }
        // Without the provider, the cache cannot validate restored author state; Component.onCompleted reports the load failure.
        if (!providerApi)
            return ;

        if (cacheCoord.initialized)
            _fetchInbox();
        else
            cacheCoord.initialize();
    }

    InboxPreferencesService {
        id: preferences

        pluginData: controller.pluginData
        pluginService: controller.pluginService
    }

    InboxMessageState {
        id: inboxMessageState

        constants: PluginConstants
        providerApi: controller.providerApi
    }

    AvatarState {
        id: avatarState
    }

    AvatarPropagationService {
        id: avatarPropagation

        onBatchReady: function(updates) {
            controller._applyLocalAvatarUpdates(updates);
        }
    }

    InboxViewState {
        id: inboxViewState

        popoutVisible: controller.popoutVisible
        sourceMessages: controller.inboxMessages
        onSettled: desktopNotifications.flushIfReady(controller.popoutVisible, isApplying, pendingCount)
    }

    InboxEnrichmentService {
        id: inboxEnrichment

        authorWorker: authorFetch
        avatarPreloader: avatarPreloaderService
        cacheCoordinator: cacheCoord
        fetchBusy: inboxFetch.isLoading
        loadAuthorInfo: controller.loadAuthorInfo
        messageState: inboxMessageState
        messages: controller.inboxMessages
        popoutApplying: inboxViewState.isApplying
        resourceRepository: resourceRepo
        tokenAvailable: controller.token !== ""
    }

    ErrorService {
        id: errorService
    }

    DesktopNotificationService {
        id: desktopNotifications

        cacheCoordinator: cacheCoord
        fallbackIcon: controller.providerIconFallback
        messageState: inboxMessageState
        notificationsEnabled: controller.enableNotifications
    }

    CacheCoordinator {
        id: cacheCoord

        cacheWorkersEnabled: controller.workerScriptsEnabled
        pollIntervalMs: controller.pollIntervalMs
        providerApi: controller.providerApi
        onCacheFailure: function(message) {
            controller._reportError("cache", message, true);
        }
        onCacheReady: controller._onCacheReady()
    }

    ResourceRepository {
        id: resourceRepo

        cacheCoordinator: cacheCoord
        onAvatarResourcesReady: function(updates) {
            for (let login in updates) {
                avatarPreloaderService.updateEntrySource(login, updates[login]);
                avatarPropagation.queue(login, updates[login]);
            }
        }
    }

    SecretStore {
        id: secretStore

        fatalOnUnavailable: true
        pluginService: controller.pluginService
        onActivationRefused: function(message) {
            controller._reportError("activation", message, false);
        }
    }

    InboxFetchService {
        id: inboxFetch

        maxPages: preferences.fetchPageLimit
        parserWorkerEnabled: controller.workerScriptsEnabled
        providerApi: controller.providerApi
        token: controller.token
        onAuthorResultReceived: function(message) {
            authorFetch.handleAuthorResult(message);
        }
        onFetchBegan: function(totalCount, unreadCount) {
            PluginLogger.debugElapsed("Widget", controller._perfStartMs, "onFetchBegin --- total=" + totalCount + " unread=" + unreadCount);
            inboxEnrichment.cancelBackgroundEnrichment();
            authorFetch.resetState();
            authorFetch.prefetchPending = false;
            controller.lastUpdated = Date.now();
        }
        onFetchFailed: function(errorMessage, wasManual) {
            PluginLogger.debugElapsed("Widget", controller._perfStartMs, "onFetchError");
            desktopNotifications.clearPending();
            authorFetch.resetState();
            controller._reportError(PluginConstants.errorScopeInbox, errorMessage, true);
            controller.lastUpdated = Date.now();
            desktopNotifications.notifyFetchError(errorMessage, wasManual);
            controller._scheduleApiStatsRefreshComplete();
            Qt.callLater(inboxOperations.processPendingReadQueue);
            Qt.callLater(inboxOperations.processPendingDoneQueue);
        }
        onFetchResultReady: function(items, unreadCount) {
            PluginLogger.debugElapsed("Widget", controller._perfStartMs, "onFetchComplete --- items=" + items.length + " unread=" + unreadCount);
            let changed = controller._applyFetchedMessages(items);
            controller.applyAutoMarking();
            authorFetch.prefetchPending = false;
            inboxEnrichment.scheduleBackgroundEnrichment(controller.inboxMessages);
            controller._finalizeFetchCycle(changed);
        }
    }

    AuthorBackgroundWorker {
        id: authorFetch

        authorsByThreadRef: controller.authorsByThread
        loadAuthorInfo: controller.loadAuthorInfo
        token: controller.token
        workerSendMessage: inboxFetch.sendWorkerMessage
        onAuthorFetchedAtChanged: function(threadId, updatedAt) {
            cacheCoord.updateAuthorFetchedAt(threadId, updatedAt);
        }
        onAuthorRequestFailed: desktopNotifications.notifyAuthorError()
        onAuthorsMerged: function(mergedAuthors, preloadAuthors, changedThreadIds) {
            // Only resolve avatar URLs for threads that actually changed
            for (let i = 0; i < changedThreadIds.length; i++) {
                let changedThreadId = changedThreadIds[i];
                if (mergedAuthors[changedThreadId])
                    resourceRepo.requestAuthorAvatars(mergedAuthors[changedThreadId]);

            }
            let changedAuthorsForCache = {
            };
            for (let cacheIndex = 0; cacheIndex < changedThreadIds.length; cacheIndex++) {
                let cacheThreadId = changedThreadIds[cacheIndex];
                changedAuthorsForCache[cacheThreadId] = mergedAuthors[cacheThreadId] || [];
            }
            controller.authorsByThread = mergedAuthors;
            cacheCoord.updateChangedAuthors(changedAuthorsForCache);
            if (preloadAuthors.length > 0)
                avatarPreloaderService.queueFromAuthors(preloadAuthors);

        }
        onExpansionUrlsDiscovered: function(threadId, urls) {
            authorFetch.enqueueAuthorUrls(RequestContracts.createUrlRequest({
                "threadId": threadId,
                "urls": urls
            }));
        }
        onPrefetchMaybeComplete: controller._tryFinalizeAuthorPrefetch()
        onSubjectWebUrlResolved: function(threadId, webUrl, subjectReference) {
            controller._updateMessageSubjectDetails(threadId, webUrl, subjectReference);
        }
    }

    InboxOperations {
        id: inboxOperations

        isLoading: inboxFetch.isLoading
        providerApi: controller.providerApi
        token: controller.token
        onIsBusyChanged: {
            refreshCoordinator.noteOperationBusyChanged(isBusy);
        }
        onAutoMarkSettled: function(summaryLines, failureText) {
            // The report of the messages taken follows its setting; failures are always passed on.
            let report = controller.preferencesService.autoMarkReportEnabled ? summaryLines : [];
            desktopNotifications.notifyAutoMarkSettled(report, failureText);
        }
        onOperationApplied: function(actionType, threadId, repositoryFullName, threadIds) {
            let result = inboxOperations.applyResult(InboxOperationRules.createOperation({
                "actionType": actionType,
                "threadId": threadId,
                "repositoryFullName": repositoryFullName,
                "threadIds": threadIds || []
            }), controller.inboxMessages);
            let itemsChanged = result.items !== controller.inboxMessages;
            if (itemsChanged) {
                controller.inboxMessages = result.items;
                inboxViewState.replace(controller.inboxMessages);
            }
            // A confirmed Done leaves the list unchanged but must still drop the thread from the cache.
            if (itemsChanged || actionType === InboxOperationKind.ThreadDoneSync)
                controller._persistMessages();

            if (itemsChanged || result.unreadChanged)
                controller.unreadCount = inboxMessageState.recalculateUnread(controller.inboxMessages);

            controller._clearError();
            controller.lastUpdated = Date.now();
        }
        onOperationError: function(errorMessage) {
            controller._reportError("operation", errorMessage, true);
        }
    }

    InboxRefreshCoordinator {
        id: refreshCoordinator

        authorWorker: authorFetch
        cacheCoordinator: cacheCoord
        enrichmentService: inboxEnrichment
        fetchService: inboxFetch
        isRefreshBusy: controller.isRefreshBusy
        operations: inboxOperations
        pollIntervalMs: controller.pollIntervalMs
        popoutVisible: controller.popoutVisible
        token: controller.token
        onMissingTokenRequested: controller._reportError(PluginConstants.errorScopeInbox, ProvidersManager.activeProperties.setupMessage || PluginConstants.missingTokenMessage, false)
        onStaleWorkRecovered: {
            controller._apiStatsCompletionPending = false;
            apiStatsCompletionTimer.stop();
        }
    }

    AvatarPreloader {
        id: avatarPreloaderService
    }

    // The probe logs stalls when diagnostics are on, and runs wake recovery while background work is in flight.
    // An idle widget with diagnostics off has nothing for it to do, so the timer stays stopped.
    Timer {
        id: uiStallProbeTimer

        objectName: "uiStallProbeTimer"
        interval: PluginConstants.profileLoggingEnabled ? PluginConstants.uiStallProbeIntervalMs : controller.idleUiStallProbeIntervalMs
        repeat: true
        running: controller.token !== "" && (PluginConstants.profileLoggingEnabled || controller.isRefreshBusy || inboxOperations.isBusy)
        onRunningChanged: {
            // A restarted probe must not measure the stopped period as a stall.
            if (!running)
                controller._lastUiStallProbeAt = 0;

        }
        onTriggered: controller._probeUiStall()
    }

    Timer {
        id: apiStatsCompletionTimer

        interval: controller.apiStatsCompletionRetryDelayMs
        repeat: false
        onTriggered: controller._tryRecordApiStatsRefreshComplete()
    }

}
