// PluginLogger.test.qml - verifies logging follows configured development flags.
import "../../../../../src/Plugin/QML/Helpers"
import QtQuick
import QtTest

TestCase {
    id: testCase

    property var capturedLogs: []
    // Duration in milliseconds of the profiled operation; above the slow-operation threshold, so it is always logged.
    readonly property int slowOperationDurationMs: 100
    // Time in milliseconds between the start stamp and the elapsed-time log call.
    readonly property int elapsedBeforeLogMs: 250
    // Largest extra time in milliseconds that the logged elapsed value may carry above elapsedBeforeLogMs.
    readonly property int elapsedToleranceMs: 50

    function cleanup() {
        PluginLogger.output = console;
    }

    function init() {
        capturedLogs = [];
        PluginLogger.output = ({
            "warn": function(message) {
                testCase.capturedLogs.push(message);
            },
            "error": function(message) {
                testCase.capturedLogs.push(message);
            }
        });
    }

    function test_logLevelsFollowConfiguredFlags() {
        PluginLogger.debug("test", "debug");
        PluginLogger.profile("test", "operation", slowOperationDurationMs, "details");
        PluginLogger.error("test", "failure");
        let expected = 0;
        if (PluginConstants.loggingEnabled) {
            expected++;
            if (PluginConstants.debugPerformanceLogging || PluginConstants.profileLoggingEnabled)
                expected++;

            if (PluginConstants.profileLoggingEnabled && (PluginConstants.profileLogAllOperations || slowOperationDurationMs >= PluginConstants.profileSlowOperationThresholdMs))
                expected++;

        }
        compare(capturedLogs.length, expected);
    }

    // The elapsed-time helper writes the milliseconds since its start in front of the text, through the same gate as debug.
    function test_debugElapsedStampsTheElapsedTime() {
        PluginLogger.debugElapsed("test", Date.now() - elapsedBeforeLogMs, "step");
        let expected = 0;
        if (PluginConstants.loggingEnabled && (PluginConstants.debugPerformanceLogging || PluginConstants.profileLoggingEnabled))
            expected = 1;

        compare(capturedLogs.length, expected);
        if (expected === 1) {
            let match = /^\[GitHubInbox\] test: \+(\d+)ms step$/.exec(capturedLogs[0]);
            let loggedElapsedMs = match ? Number(match[1]) : -1;
            verify(loggedElapsedMs >= elapsedBeforeLogMs && loggedElapsedMs < elapsedBeforeLogMs + elapsedToleranceMs, capturedLogs[0]);
        }
    }

    name: "PluginLogger"
}
