// AvatarDownloadWorker.test.qml - bounds retries and completion for built-in avatar downloads.
import "../../../../../src/Plugin/QML/BackgroundWorkers"
import DuxTestDoubles
import QtQuick
import QtTest

TestCase {
    id: testCase

    // Retry window in milliseconds given to the worker under test; one second is short enough for the expiry test.
    readonly property int testRetryWindowMs: 1000
    // Age in milliseconds of the first attempt in the expired-window test, which is older than the retry window.
    readonly property int expiredAttemptAgeMs: 2000
    // Attempts made when every attempt fails: the first attempt plus the two allowed retries.
    readonly property int allFailedAttemptCount: 3
    // Idle time in milliseconds that lets any extra retry start before the process count is checked.
    readonly property int settleWaitMs: 20

    // Create a worker whose downloads run through the simulated process and report to the spy.
    function createWorker() {
        let component = Qt.createComponent("../../../../../src/Plugin/QML/BackgroundWorkers/AvatarDownloadWorker.qml");
        compare(component.status, Component.Ready, component.errorString());
        let worker = component.createObject(testCase, {
            "autoStart": false,
            "maximumRetries": 2,
            "retryDelayMs": 1,
            "retryWindowMs": testCase.testRetryWindowMs
        });
        finished.target = worker;
        finished.clear();
        return worker;
    }

    // Each test starts with the default simulated command, so no earlier script leaks in.
    function init() {
        ProcessSimulator.reset();
    }

    // A long first attempt must not start retries outside the provider's time window.
    function test_expiredRetryWindow() {
        ProcessSimulator.responder = function() {
            return {
                "exitCode": 1
            };
        };
        let worker = createWorker();
        worker.startAttempt();
        worker.startedAtMs = Date.now() - testCase.expiredAttemptAgeMs;
        tryCompare(finished, "count", 1);
        compare(worker.attempts, 1);
        compare(finished.signalArguments[0][0], false);
        compare(ProcessSimulator.runs.length, 1);
        worker.destroy();
    }

    // The provider retry count caps attempts even when every attempt fails at once.
    function test_retryCountIsBounded() {
        ProcessSimulator.responder = function() {
            return {
                "exitCode": 1
            };
        };
        let worker = createWorker();
        worker.startAttempt();
        tryCompare(finished, "count", 1);
        compare(worker.attempts, testCase.allFailedAttemptCount);
        compare(worker.completed, true);
        compare(finished.signalArguments[0][0], false);
        wait(testCase.settleWaitMs);
        compare(ProcessSimulator.runs.length, testCase.allFailedAttemptCount);
        compare(finished.count, 1);
        worker.destroy();
    }

    // A recovered request reports success only once and does not continue retrying.
    function test_retryThenSuccess() {
        let exits = [1, 0];
        ProcessSimulator.responder = function() {
            return {
                "exitCode": exits.shift()
            };
        };
        let worker = createWorker();
        worker.startAttempt();
        tryCompare(finished, "count", 1);
        compare(worker.attempts, 2);
        compare(finished.signalArguments[0][0], true);
        wait(testCase.settleWaitMs);
        compare(ProcessSimulator.runs.length, 2);
        compare(finished.count, 1);
        worker.destroy();
    }

    name: "AvatarDownloadWorker"

    SignalSpy {
        id: finished

        signalName: "finished"
    }

}
