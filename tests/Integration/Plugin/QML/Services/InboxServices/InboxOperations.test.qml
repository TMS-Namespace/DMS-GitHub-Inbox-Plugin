// InboxOperations.test.qml - covers optimistic inbox operations and state reconciliation.
import "../../../../../../src/Plugin/JS/Contracts/Inbox/InboxOperationKind.js" as InboxOperationKind
import "../../../../../../src/Plugin/JS/Helpers/Inbox/InboxOperationRules.js" as InboxOperationRules
import "../../../../../../src/Plugin/QML"
import DuxTestDoubles
import QtQuick
import QtTest

TestCase {
    // Last-updated time in milliseconds of the newer thread, which sorts first in the list.
    readonly property int newerUpdatedAtMs: 20
    // Last-updated time in milliseconds of the older thread, which sorts after the newer one.
    readonly property int olderUpdatedAtMs: 10
    // Stand-in provider request: it runs the simulated command and reads the response the way the provider does.
    property var fakeProviderApi: ({
        "buildThreadActionRequest": function(token, action, threadId) {
            return {
                "command": ["true"],
                "stdin": "Authorization: token " + token + "\n"
            };
        },
        "readMutationResult": function(stdoutText) {
            let statusCode = String(stdoutText || "").trim();
            let success = statusCode === "204";
            return {
                "success": success,
                "errorMessage": success ? "" : "Action failed (HTTP " + statusCode + ")."
            };
        }
    })

    // Build the plain operation that applyResult reads, so each test states only what it changes.
    function operation(actionType, threadId, repositoryFullName, threadIds) {
        return InboxOperationRules.createOperation({
            "actionType": actionType,
            "threadId": threadId,
            "repositoryFullName": repositoryFullName,
            "threadIds": threadIds
        });
    }

    function init() {
        ProcessSimulator.reset();
        appliedSpy.clear();
        errorSpy.clear();
        operations.providerApi = fakeProviderApi;
        operations.token = "ghp_test";
        operations.resetState();
        operations.pendingDoneThreadState = ({
        });
        operations.pendingReadMessagesByThread = ({
        });
        operations.pendingDoneMessagesByThread = ({
        });
    }

    // A provider success applies the read state exactly once and reports no error.
    function test_acceptedMutationAppliesOnlyAfterProviderSuccess() {
        ProcessSimulator.responder = function() {
            return {
                "exitCode": 0,
                "stdout": ["204"]
            };
        };
        operations.markThreadAsRead("42");
        tryCompare(appliedSpy, "count", 1);
        compare(appliedSpy.signalArguments[0][0], "thread_read");
        compare(appliedSpy.signalArguments[0][1], "42");
        compare(errorSpy.count, 0);
    }

    function test_bulkReadAndRepositoryDoneOnlyTouchSelectedThreads() {
        let messages = [{
            "threadId": "a",
            "repository": "owner/one",
            "unread": true
        }, {
            "threadId": "b",
            "repository": "owner/one",
            "unread": true
        }, {
            "threadId": "c",
            "repository": "owner/two",
            "unread": true
        }];
        let readResult = operations.applyResult(operation("threads_read", "", "", ["b"]), messages);
        compare(readResult.items[0].unread, true);
        compare(readResult.items[1].unread, false);
        compare(readResult.items[2].unread, true);
        let doneResult = operations.applyResult(operation("repo_done", "", "owner/one", ["a"]), messages);
        compare(doneResult.items.length, 2);
        compare(doneResult.items[0].threadId, "b");
        compare(doneResult.items[1].threadId, "c");
    }

    function test_doneMutationCanRollbackOrCommit() {
        let messages = [{
            "threadId": "thread-a",
            "unread": true,
            "updatedAtMs": newerUpdatedAtMs
        }, {
            "threadId": "thread-b",
            "unread": true,
            "updatedAtMs": olderUpdatedAtMs
        }];
        let hidden = operations.applyResult(operation("thread_done", "thread-a", "", []), messages);
        compare(hidden.items.length, 1);
        compare(hidden.items[0].threadId, "thread-b");
        compare(operations.pendingDoneMessagesByThread["thread-a"].unread, true);
        let rolledBack = operations.applyResult(operation("thread_done_revert", "thread-a", "", []), hidden.items);
        compare(rolledBack.items.length, 2);
        compare(rolledBack.items[0].threadId, "thread-a");
        verify(rolledBack.unreadChanged);
        hidden = operations.applyResult(operation("thread_done", "thread-a", "", []), messages);
        operations.applyResult(operation("thread_done_sync", "thread-a", "", []), hidden.items);
        compare(operations.pendingDoneThreadState["thread-a"], undefined);
        compare(operations.pendingDoneMessagesByThread["thread-a"], undefined);
    }

    // A process that exits with an error reports the token-permission message without applying anything.
    function test_failedProcessReportsTokenPermissionMessage() {
        ProcessSimulator.responder = function() {
            return {
                "exitCode": 1,
                "stdout": []
            };
        };
        operations.markThreadAsRead("42");
        tryCompare(errorSpy, "count", 1);
        compare(errorSpy.signalArguments[0][0], "Action failed. Check token permissions.");
        compare(appliedSpy.count, 0);
    }

    function test_mutationAsksTheProviderForItsRequestWithTheToken() {
        let requested = [];
        let recordingApi = Object.assign({
        }, fakeProviderApi, {
            "buildThreadActionRequest": function(token, action, threadId) {
                requested.push([token, action, threadId]);
                return fakeProviderApi.buildThreadActionRequest(token, action, threadId);
            }
        });
        operations.providerApi = recordingApi;
        ProcessSimulator.responder = function() {
            return {
                "exitCode": 0,
                "stdout": ["204"]
            };
        };
        operations.markThreadAsRead("42");
        tryCompare(appliedSpy, "count", 1);
        compare(JSON.stringify(requested), JSON.stringify([["ghp_test", "read", "42"]]));
        compare(ProcessSimulator.runs[0].stdin, "Authorization: token ghp_test\n");
    }

    function test_pendingReadStateIsAppliedToARefreshedMessage() {
        operations.pendingReadMessagesByThread = ({
            "thread-a": true
        });
        let source = [{
            "threadId": "thread-a",
            "unread": true
        }, {
            "threadId": "thread-b",
            "unread": true
        }];
        let result = operations.applyPendingReadState(source);
        compare(result[0].unread, false);
        compare(result[1].unread, true);
        compare(source[0].unread, true);
    }

    function test_readMutationRollsBackAndKeepsOtherMessages() {
        let messages = [{
            "threadId": "thread-a",
            "unread": true
        }, {
            "threadId": "thread-b",
            "unread": true
        }];
        let optimistic = operations.applyResult(operation("thread_read_pending", "thread-a", "", []), messages);
        compare(optimistic.items[0].unread, false);
        compare(optimistic.items[1].unread, true);
        compare(operations.pendingReadMessagesByThread["thread-a"].unread, true);
        let rolledBack = operations.applyResult(operation("thread_read_revert", "thread-a", "", []), optimistic.items);
        compare(rolledBack.items[0].unread, true);
        compare(rolledBack.items[1].unread, true);
        compare(operations.pendingReadMessagesByThread["thread-a"], undefined);
    }

    // A rejected optimistic Done request is rolled back once the provider reports the failure.
    function test_rejectedDoneMutationRollsBack() {
        ProcessSimulator.responder = function() {
            return {
                "exitCode": 0,
                "stdout": ["500"]
            };
        };
        operations.markThreadDone("42");
        tryCompare(appliedSpy, "count", 2);
        compare(appliedSpy.signalArguments[0][0], "thread_done");
        compare(appliedSpy.signalArguments[1][0], "thread_done_revert");
        compare(appliedSpy.signalArguments[1][1], "42");
        compare(errorSpy.count, 1);
    }

    // An HTTP rejection from the provider surfaces its message and does not apply the read state.
    function test_rejectedMutationReportsTheProviderError() {
        ProcessSimulator.responder = function() {
            return {
                "exitCode": 0,
                "stdout": ["403"]
            };
        };
        operations.markThreadAsRead("42");
        tryCompare(errorSpy, "count", 1);
        compare(errorSpy.signalArguments[0][0], "Action failed (HTTP 403).");
        compare(appliedSpy.count, 0);
    }

    // A request the provider cannot build fails like a rejected process: the optimistic read rolls back and the error is reported.
    function test_rejectedRequestRollsBackAndReportsTheRejection() {
        operations.providerApi = Object.assign({
        }, fakeProviderApi, {
            "buildThreadActionRequest": function() {
                return null;
            }
        });
        operations.markThreadReadAfterOpen("42");
        tryCompare(appliedSpy, "count", 2);
        compare(appliedSpy.signalArguments[0][0], InboxOperationKind.ThreadReadPending);
        compare(appliedSpy.signalArguments[1][0], InboxOperationKind.ThreadReadRevert);
        compare(appliedSpy.signalArguments[1][1], "42");
        tryCompare(errorSpy, "count", 1);
        compare(errorSpy.signalArguments[0][0], "The provider rejected this inbox operation.");
        compare(ProcessSimulator.runs.length, 0);
    }

    // A read queued while a fetch runs is held back until the fetch ends, then starts.
    function test_queuedReadWaitsForTheFetchToEnd() {
        ProcessSimulator.responder = function() {
            return {
                "exitCode": 0,
                "stdout": ["204"]
            };
        };
        operations.isLoading = true;
        operations.markThreadReadAfterOpen("42");
        compare(appliedSpy.count, 1);
        compare(ProcessSimulator.runs.length, 0);
        operations.isLoading = false;
        operations.processPendingReadQueue();
        tryCompare(appliedSpy, "count", 2);
        compare(appliedSpy.signalArguments[1][0], InboxOperationKind.ThreadReadSync);
        compare(ProcessSimulator.runs.length, 1);
    }

    name: "InboxOperations"

    // Records what the operations report once a simulated provider mutation has finished.
    SignalSpy {
        id: appliedSpy

        signalName: "operationApplied"
        target: operations
    }

    SignalSpy {
        id: errorSpy

        signalName: "operationError"
        target: operations
    }

    InboxOperations {
        id: operations
    }

}
