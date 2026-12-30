// InboxOperations.qml - coordinates inbox actions, optimistic state and serialized mutations.
pragma ComponentBehavior: Bound

import "../.."
import "../../../JS/Contracts/Automation/AutoMarkAction.js" as AutoMarkAction
import "../../../JS/Contracts/Inbox/InboxOperationKind.js" as InboxOperationKind
import "../../../JS/Contracts/ThreadActionVerb.js" as ThreadActionVerb
import "../../../JS/Helpers/Inbox/AutoMarkReport.js" as AutoMarkReport
import "../../../JS/Helpers/Inbox/InboxOperationRules.js" as InboxOperationRules
import QtQuick

Item {
    id: operations

    readonly property bool isBusy: mutationService.isOperating || mutationQueue.hasPending
    property bool isLoading: false
    property alias isOperating: mutationService.isOperating
    property alias operationGeneration: mutationService.operationGeneration
    property alias pendingDoneMessagesByThread: operationState.pendingDoneMessagesByThread
    property alias pendingDoneThreadState: operationState.pendingDoneThreadState
    property alias pendingReadMessagesByThread: operationState.pendingReadMessagesByThread
    property var providerApi: null
    // The auto-marking runs that still wait for their requests, keyed by action.
    property var autoMarkRuns: ({
    })
    // The threads whose auto-marked Done request is queued or in flight. They stay in the list until the provider accepts the request, so this set stops a later fetch from queuing them twice.
    property var autoMarkDonePendingByThread: ({
    })
    property string token: ""

    signal operationApplied(string actionType, string threadId, string repositoryFullName, var threadIds)
    signal operationError(string errorMessage)
    // Reports a finished auto-marking run: the per-repository lines for the marked messages and the failure text, empty when nothing failed.
    signal autoMarkSettled(var summaryLines, string failureText)
    signal stateUpdated()

    // Reserve Done IDs until the corresponding requests complete or fail.
    function _addPendingDoneThreadIds(threadIds) {
        operationState._addPendingDoneThreadIds(threadIds);
    }

    // Require a token and idle fetch/mutation queues before accepting a public action.
    function _canStartPublicOperation() {
        return token !== "" && !isLoading && !isBusy;
    }

    // Emit rollback actions for failed optimistic read or Done requests.
    function _handleMutationFailure(actionType, threadId) {
        if (actionType === InboxOperationKind.ThreadDoneSync && threadId)
            operationApplied(InboxOperationKind.ThreadDoneRevert, threadId, "", []);

        if (actionType === InboxOperationKind.ThreadReadSync && threadId)
            operationApplied(InboxOperationKind.ThreadReadRevert, threadId, "", []);

    }

    // Give queued read requests priority over Done requests while keeping mutations serial.
    function _processPendingOperationQueues() {
        processPendingReadQueue();
        if (!isOperating)
            processPendingDoneQueue();

    }

    // Enqueue distinct Done threads and start one when the service is available.
    function _queueThreadDoneSync(threadIds) {
        mutationQueue.enqueueDone(threadIds);
        processPendingDoneQueue();
    }

    // Enqueue distinct read threads and start one when the service is available.
    function _queueThreadReadSync(threadIds) {
        mutationQueue.enqueueRead(threadIds);
        processPendingReadQueue();
    }

    // Send an action to the provider-backed mutation service.
    function _runProviderMutation(request, actionType, threadId, repositoryFullName) {
        mutationService.run(request, actionType, threadId, repositoryFullName);
    }

    // Count the result of a sync request toward the auto-marking run that selected its thread, and report the run once it settles.
    function _recordAutoMarkOutcome(actionType, threadId, success, errorMessage) {
        let action = "";
        if (actionType === InboxOperationKind.ThreadDoneSync)
            action = AutoMarkAction.Done;
        else if (actionType === InboxOperationKind.ThreadReadSync)
            action = AutoMarkAction.Read;
        let run = action ? autoMarkRuns[action] : null;
        if (run && AutoMarkReport.recordOutcome(run, threadId, success, errorMessage))
            _settleAutoMarkRun(action);

    }

    // Report the finished run of one action, then forget it so a later fetch starts a new run.
    function _settleAutoMarkRun(action) {
        let run = autoMarkRuns[action];
        delete autoMarkRuns[action];
        autoMarkSettled(AutoMarkReport.summaryLines(run), AutoMarkReport.failureText(run));
    }

    // Report whether a thread's auto-marked Done request is still queued or in flight, so a fetch does not select it again.
    function isAutoMarkDonePending(threadId) {
        return autoMarkDonePendingByThread[threadId] === true;
    }

    // Remember the threads whose auto-marked Done requests are now queued.
    function _markAutoDonePending(threadIds) {
        let next = Object.assign({
        }, autoMarkDonePendingByThread);
        for (let threadId of threadIds) next[threadId] = true
        autoMarkDonePendingByThread = next;
    }

    // Forget a thread's auto-marked Done request once its provider result has arrived, whether it was accepted or rejected.
    function _releaseAutoDonePending(actionType, threadId) {
        if (actionType !== InboxOperationKind.ThreadDoneSync || !autoMarkDonePendingByThread[threadId])
            return ;

        let next = Object.assign({
        }, autoMarkDonePendingByThread);
        delete next[threadId];
        autoMarkDonePendingByThread = next;
    }

    // Preserve optimistic read flags when a refreshed snapshot arrives.
    function applyPendingReadState(messages) {
        return operationState.applyPendingReadState(messages);
    }

    // Apply a completed or optimistic action to the message snapshot; the operation comes from InboxOperationRules.createOperation.
    function applyResult(operation, messages) {
        return operationState.applyResult(operation, messages);
    }

    // Request the provider's all-read action when no fetch or mutation is active.
    function markAllAsRead() {
        if (!_canStartPublicOperation())
            return ;

        _runProviderMutation(providerApi ? providerApi.buildMarkAllReadRequest(token) : null, "all_read", "", "");
    }

    // Request the provider's repository-read action when no fetch or mutation is active.
    function markRepoAsRead(repositoryFullName) {
        if (!repositoryFullName)
            return ;

        if (!_canStartPublicOperation())
            return ;

        _runProviderMutation(providerApi ? providerApi.buildContainerReadRequest(token, repositoryFullName) : null, "repo_read", "", repositoryFullName);
    }

    // Hide the supplied repository messages immediately and queue per-thread Done requests.
    function markRepoDone(repositoryFullName, messages) {
        if (!repositoryFullName)
            return ;

        if (!_canStartPublicOperation())
            return ;

        let threadIds = [];
        for (let index = 0; index < messages.length; index++) {
            let item = messages[index];
            if (item.repository === repositoryFullName && item.threadId)
                threadIds.push(item.threadId);

        }
        if (threadIds.length === 0)
            return ;

        operationApplied(InboxOperationKind.RepoDone, "", repositoryFullName, threadIds);
        _addPendingDoneThreadIds(threadIds);
        _queueThreadDoneSync(threadIds);
    }

    // Request a thread read mutation when no fetch or mutation is active.
    function markThreadAsRead(threadId) {
        if (!threadId)
            return ;

        if (!_canStartPublicOperation())
            return ;

        _runProviderMutation(providerApi ? providerApi.buildThreadActionRequest(token, ThreadActionVerb.Read, threadId) : null, InboxOperationKind.ThreadRead, threadId, "");
    }

    // Hide a thread immediately and queue its remote Done request.
    function markThreadDone(threadId) {
        if (!threadId)
            return ;

        if (!_canStartPublicOperation())
            return ;

        operationApplied(InboxOperationKind.ThreadDone, threadId, "", []);
        _addPendingDoneThreadIds([threadId]);
        _queueThreadDoneSync([threadId]);
    }

    // Mark an opened thread read immediately and queue its remote read request.
    function markThreadReadAfterOpen(threadId) {
        if (!threadId)
            return ;

        if (!token)
            return ;

        operationApplied(InboxOperationKind.ThreadReadPending, threadId, "", []);
        _queueThreadReadSync([threadId]);
    }

    // Mark unread members of the supplied message set read and queue their remote requests.
    function markThreadsAsRead(messages) {
        if (!_canStartPublicOperation())
            return ;

        let threadIds = InboxOperationRules.collectThreadIds(messages, true);
        if (threadIds.length === 0)
            return ;

        operationApplied(InboxOperationKind.ThreadsRead, "", "", threadIds);
        _queueThreadReadSync(threadIds);
    }

    // Hide distinct threads in the supplied message set and queue remote Done requests.
    function markThreadsDone(messages) {
        if (!_canStartPublicOperation())
            return ;

        let threadIds = InboxOperationRules.collectThreadIds(messages, false);
        if (threadIds.length === 0)
            return ;

        operationApplied(InboxOperationKind.ThreadsDone, "", "", threadIds);
        _addPendingDoneThreadIds(threadIds);
        _queueThreadDoneSync(threadIds);
    }

    // Apply auto-marking to the selected messages, as read or done, and queue their remote requests.
    // Done follows the manual Done path: the same queue and the same provider request. Unlike a manual Done, it changes nothing locally, so the thread stays listed until the provider accepts it.
    // Read stays optimistic, as a manual read is. Auto-marking runs while the fetch is still loading, so the queue starts the requests once the fetch cycle ends.
    // The threads join the run of their action, which reports once every one of its requests has a result.
    function markThreadsAutomatically(messages, action) {
        let isDone = action === AutoMarkAction.Done;
        let threadIds = InboxOperationRules.collectThreadIds(messages, !isDone);
        if (isDone) {
            let notPending = [];
            for (let threadId of threadIds) {
                if (!isAutoMarkDonePending(threadId))
                    notPending.push(threadId);

            }
            threadIds = notPending;
        }
        if (threadIds.length === 0)
            return ;

        let runAction = isDone ? AutoMarkAction.Done : AutoMarkAction.Read;
        let run = autoMarkRuns[runAction] || AutoMarkReport.createRun(runAction);
        AutoMarkReport.addThreads(run, threadIds, messages);
        autoMarkRuns[runAction] = run;
        if (isDone) {
            _markAutoDonePending(threadIds);
            _queueThreadDoneSync(threadIds);
            return ;
        }
        operationApplied(InboxOperationKind.ThreadsRead, "", "", threadIds);
        _queueThreadReadSync(threadIds);
    }

    // Start one queued Done mutation when the provider and widget are ready.
    function processPendingDoneQueue() {
        if (!token || isOperating || isLoading)
            return ;

        let threadId = mutationQueue.takeDone();
        if (threadId)
            _runProviderMutation(providerApi ? providerApi.buildThreadActionRequest(token, ThreadActionVerb.Done, threadId) : null, InboxOperationKind.ThreadDoneSync, threadId, "");

    }

    // Start one queued read mutation when the provider and widget are ready.
    function processPendingReadQueue() {
        if (!token || isOperating || isLoading)
            return ;

        let threadId = mutationQueue.takeRead();
        if (threadId)
            _runProviderMutation(providerApi ? providerApi.buildThreadActionRequest(token, ThreadActionVerb.Read, threadId) : null, InboxOperationKind.ThreadReadSync, threadId, "");

    }

    // Invalidate active requests and clear queued and optimistic work; auto-marking runs still waiting settle as stopped, not failed.
    function resetState() {
        for (let action of Object.keys(autoMarkRuns)) {
            AutoMarkReport.stopRun(autoMarkRuns[action]);
            _settleAutoMarkRun(action);
        }
        autoMarkDonePendingByThread = ({
        });
        mutationService.reset();
        mutationQueue.reset();
        operationState.reset();
    }

    visible: false

    InboxOperationState {
        id: operationState
    }

    InboxMutationQueue {
        id: mutationQueue
    }

    InboxMutationService {
        id: mutationService

        isLoading: operations.isLoading
        providerApi: operations.providerApi
        token: operations.token
        onMutationFinished: (actionType, threadId, repositoryFullName, success, errorMessage) => {
            if (success) {
                operations.operationApplied(actionType, threadId, repositoryFullName, []);
            } else {
                operations._handleMutationFailure(actionType, threadId);
                operations.operationError(errorMessage);
            }
            operations._releaseAutoDonePending(actionType, threadId);
            operations._recordAutoMarkOutcome(actionType, threadId, success, errorMessage);
            Qt.callLater(operations._processPendingOperationQueues);
        }
    }

}
