// AuthorRequestService.test.qml - verifies that author requests hand the token and URLs to the provider builder that matches the request, and report the completed process.
import "../../../../../../src/Plugin/QML" as Plugin
import DuxTestDoubles
import QtQuick
import QtTest

TestCase {
    id: testCase

    // Generation given to an automatic prefetch request; the owner uses generations to discard stale results.
    readonly property int automaticRequestGeneration: 4
    // Generation given to an explicit fetch request.
    readonly property int explicitRequestGeneration: 7
    // Generation given to the request whose output is checked, so the reported generation is distinct.
    readonly property int outputRequestGeneration: 9
    // Generation given to the request whose process fails.
    readonly property int failedRequestGeneration: 3
    // Exit code that the simulated failing process reports.
    readonly property int failedExitCode: 22
    // Bytes in the two buffered output lines, each line plus its newline (6 + 1 + 6 + 1).
    readonly property int bufferedOutputBytes: 14
    // Position of the buffered output text in the finished signal arguments.
    readonly property int bufferArgumentIndex: 3
    // Position of the buffered byte count in the finished signal arguments.
    readonly property int bufferBytesArgumentIndex: 4
    // Records each build so the tests can check which builder ran with which token and URLs.
    property var builds: []
    // Stand-in for the provider API: each builder returns a harmless command and the stdin it was given.
    property var fakeProviderApi: ({
        "buildAuthorExpansionRequest": function(token, urls) {
            testCase.builds = testCase.builds.concat([{
                "kind": "expansion",
                "token": token,
                "urls": urls
            }]);
            return {
                "command": ["true"],
                "stdin": token + "\n"
            };
        },
        "buildAuthorFetchRequest": function(token, urls) {
            testCase.builds = testCase.builds.concat([{
                "kind": "fetch",
                "token": token,
                "urls": urls
            }]);
            return {
                "command": ["true"],
                "stdin": token + "\n"
            };
        }
    })

    // Each test starts with the default simulated command, so no earlier script leaks in.
    function init() {
        ProcessSimulator.reset();
    }

    // Start one request and wait for its simulated process to finish, so no run outlives its test.
    function startRequest(request, generation) {
        builds = [];
        finishedSpy.clear();
        service.startRequest(request, generation, "ghp_test");
        tryCompare(finishedSpy, "count", 1);
    }

    function test_automaticRequestsUseTheExpansionBuilder() {
        startRequest({
            "automaticPrefetch": true,
            "urls": ["https://api.github.com/a", "https://api.github.com/b"]
        }, testCase.automaticRequestGeneration);
        compare(builds.length, 1);
        compare(builds[0].kind, "expansion");
        compare(builds[0].token, "ghp_test");
        compare(JSON.stringify(builds[0].urls), JSON.stringify(["https://api.github.com/a", "https://api.github.com/b"]));
    }

    // The finished signal carries the generation, the exit code and every buffered output line.
    function test_completedRequestReportsExitAndBufferedOutput() {
        ProcessSimulator.responder = function() {
            return {
                "exitCode": 0,
                "stdout": ["line-a", "line-b"]
            };
        };
        startRequest({
            "automaticPrefetch": false,
            "urls": ["https://api.github.com/c"]
        }, testCase.outputRequestGeneration);
        let reported = finishedSpy.signalArguments[0];
        compare(reported[1], testCase.outputRequestGeneration);
        compare(reported[2], 0);
        compare(reported[testCase.bufferArgumentIndex], "line-a\nline-b\n");
        compare(reported[testCase.bufferBytesArgumentIndex], testCase.bufferedOutputBytes);
        compare(ProcessSimulator.runs.length, 1);
        compare(ProcessSimulator.runs[0].stdin, "ghp_test\n");
    }

    function test_explicitRequestsUseTheFetchBuilder() {
        startRequest({
            "automaticPrefetch": false,
            "urls": ["https://api.github.com/c"]
        }, testCase.explicitRequestGeneration);
        compare(builds.length, 1);
        compare(builds[0].kind, "fetch");
        compare(builds[0].token, "ghp_test");
        compare(builds[0].urls[0], "https://api.github.com/c");
    }

    // A failed process reports its own exit code, so the owner can log and retry it.
    function test_failedRequestReportsItsExitCode() {
        ProcessSimulator.responder = function() {
            return {
                "exitCode": testCase.failedExitCode,
                "stdout": []
            };
        };
        startRequest({
            "automaticPrefetch": true,
            "urls": ["https://api.github.com/d"]
        }, testCase.failedRequestGeneration);
        let reported = finishedSpy.signalArguments[0];
        compare(reported[1], testCase.failedRequestGeneration);
        compare(reported[2], testCase.failedExitCode);
        compare(reported[testCase.bufferArgumentIndex], "");
    }

    name: "AuthorRequestService"

    SignalSpy {
        id: finishedSpy

        signalName: "finished"
        target: service
    }

    Plugin.AuthorRequestService {
        id: service

        providerApi: testCase.fakeProviderApi
    }

}
