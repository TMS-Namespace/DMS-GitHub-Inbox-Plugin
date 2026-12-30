// AuthorBackgroundWorker.test.qml - verifies author request completion and stale-result handling.
import "../../../../../src/Plugin/JS/Contracts/RequestContracts.js" as RequestContracts
import "../../../../../src/Plugin/QML" as Plugin
import "../../../../../src/Plugin/QML/BackgroundWorkers"
import QtQuick
import QtTest

TestCase {
    id: testCase

    property var parserMessage: null
    readonly property string subjectUrl: "https://api.github.com/repos/owner/repo/pulls/42"
    // Buffer size in bytes of the stale request output, which the worker must ignore.
    readonly property int staleBufferBytes: 5
    // Buffer size in bytes of the "test-response" output (13 characters).
    readonly property int responseBufferBytes: 13
    // Exit code curl reports for an HTTP error response, which FetchAuthors.sh now propagates.
    readonly property int httpErrorExitCode: 22

    function cleanup() {
        worker.clearAllState();
    }

    function init() {
        worker.clearAllState();
        worker.loadAuthorInfo = true;
        worker.token = "test-only";
        parserMessage = null;
        completedSpy.clear();
    }

    function outcome(generation, exitCode, buffer, bufferBytes) {
        return RequestContracts.createRequestOutcome({
            "generation": generation,
            "exitCode": exitCode,
            "buffer": buffer,
            "bufferBytes": bufferBytes,
            "startedAt": Date.now()
        });
    }

    function request() {
        return {
            "threadId": "42",
            "urls": [subjectUrl],
            "updatedAt": "2026-10-24T10:00:00Z",
            "subjectType": "PullRequest",
            "reason": "comment",
            "automaticPrefetch": false
        };
    }

    // A failed request reports its exit code so the controller can tell the user, and it still leaves the URLs retryable.
    function test_failedRequestRaisesAuthorFailureWithItsExitCode() {
        failureSpy.clear();
        worker.requestsInFlight = 1;
        worker.handleRequestFinished(request(), outcome(worker.requestGeneration, httpErrorExitCode, "", 0));
        compare(failureSpy.count, 1);
        compare(failureSpy.signalArguments[0][0], httpErrorExitCode);
        compare(worker.fetchedUrlsByThread["42"], undefined);
    }

    function test_failedRequestReleasesSlotWithoutMarkingUrlsFetched() {
        worker.requestsInFlight = 1;
        worker.markThreadUrlsActive("42", [subjectUrl]);
        worker.handleRequestFinished(request(), outcome(worker.requestGeneration, 1, "", 0));
        compare(worker.requestsInFlight, 0);
        compare(worker.activeUrlsByThread["42"], undefined);
        compare(worker.fetchedUrlsByThread["42"], undefined);
        compare(parserMessage, null);
        compare(completedSpy.count, 1);
    }

    function test_obsoleteRequestAndParserResultsAreIgnored() {
        let generation = worker.requestGeneration;
        worker.requestsInFlight = 1;
        worker.resetState();
        worker.handleRequestFinished(request(), outcome(generation, 0, "stale", staleBufferBytes));
        worker.handleAuthorResult({
            "generation": generation,
            "threadId": "42",
            "authors": [{
                "login": "stale",
                "type": "User"
            }]
        });
        compare(worker.requestsInFlight, 0);
        compare(parserMessage, null);
        compare(Object.keys(worker.cloneAuthorsByThread({
        })).length, 0);
        verify(!worker.isBusy);
    }

    function test_subjectPolicyFiltersAutomationAndLimitsVisibleParticipants() {
        let participants = [{
            "login": "author"
        }, {
            "login": "github-actions[bot]"
        }, {
            "login": "commenter"
        }, {
            "login": "reviewer"
        }, {
            "login": "another"
        }];
        let pullRequest = worker.providerApi.normalizeAuthorsForSubject("PullRequest", "comment", participants);
        compare(pullRequest.length, Plugin.ProvidersManager.activeProperties.maximumDisplayedAuthors);
        compare(pullRequest[0].login, "author");
        compare(pullRequest[1].login, "commenter");
        compare(pullRequest[2].login, "reviewer");
        let workflow = worker.providerApi.normalizeAuthorsForSubject("CheckSuite", "ci_activity", participants);
        compare(workflow.length, 1);
        compare(workflow[0].login, "author");
    }

    function test_successWaitsForParserAndMergesParticipants() {
        worker.requestsInFlight = 1;
        worker.markThreadUrlsActive("42", [subjectUrl]);
        let generation = worker.requestGeneration;
        worker.handleRequestFinished(request(), outcome(generation, 0, "test-response", responseBufferBytes));
        compare(worker.requestsInFlight, 1);
        verify(worker.fetchedUrlsByThread["42"][subjectUrl]);
        compare(parserMessage.buffer, "test-response");
        compare(parserMessage.generation, generation);
        worker.handleAuthorResult({
            "generation": generation,
            "threadId": "42",
            "updatedAt": "2026-10-24T10:00:00Z",
            "subjectType": "PullRequest",
            "reason": "comment",
            "authors": [{
                "login": "author",
                "type": "User"
            }, {
                "login": "commenter",
                "type": "User"
            }]
        });
        compare(worker.requestsInFlight, 0);
        let snapshot = worker.cloneAuthorsByThread({
        });
        compare(snapshot["42"].length, 2);
        compare(snapshot["42"][0].login, "author");
        compare(snapshot["42"][1].login, "commenter");
        verify(worker.hasPendingPrefetchWork());
    }

    name: "AuthorBackgroundWorker"

    Plugin.AuthorBackgroundWorker {
        id: worker

        workerSendMessage: function(message) {
            testCase.parserMessage = message;
        }
    }

    SignalSpy {
        id: failureSpy

        signalName: "authorRequestFailed"
        target: worker
    }

    SignalSpy {
        id: completedSpy

        signalName: "prefetchMaybeComplete"
        target: worker
    }

}
