// ApiCallStats.test.qml - verifies shared statistics and epoch-safe refresh duration accounting.
pragma ComponentBehavior: Bound

import "../../../../../../src/Plugin/JS/Helpers/PluginJsConstants.js" as PluginJsConstants
import "../../../../../../src/Plugin/QML" as Plugin
import QtQuick
import QtTest

TestCase {
    id: testCase

    // Number of calls recorded in the simple hourly and sleep scenarios.
    readonly property int sampleCallCount: 2
    // Number of calls recorded in the refresh-completion scenarios.
    readonly property int refreshCallCount: 3
    // Number of calls recorded in the settings-view scenario.
    readonly property int settingsCallCount: 4
    // Duration of one simulated refresh in milliseconds (1.5 seconds).
    readonly property int simulatedRefreshDurationMs: 1500
    // Lifetime duration total above the 32-bit integer limit, used to prove the total does not overflow.
    readonly property real largeLifetimeDurationMs: 3000000000
    // Width in pixels of the settings statistics view created by the view scenario.
    readonly property int statsViewWidthPx: 500

    function cleanup() {
        init();
    }

    // A singleton must start with fresh state for each statistics scenario.
    function init() {
        Plugin.ApiCallStats._hourlyRefreshes = [];
        Plugin.ApiCallStats._timestamps = [];
        Plugin.ApiCallStats._refreshStartMs = 0;
        Plugin.ApiCallStats._totalDurationMs = 0;
        Plugin.ApiCallStats.sessionCalls = 0;
        Plugin.ApiCallStats.totalCalls = 0;
        Plugin.ApiCallStats.totalRefreshCount = 0;
        Plugin.ApiCallStats.lastSessionCalls = 0;
        Plugin.ApiCallStats.lastSessionDurationSeconds = 0;
        Plugin.ApiCallStats.lastSessionSleepDetected = false;
        Plugin.ApiCallStats._prune();
    }

    function test_duplicateCompletionDoesNotEraseOrCountTheSnapshotAgain() {
        Plugin.ApiCallStats.resetSession();
        Plugin.ApiCallStats.recordCalls(testCase.refreshCallCount);
        Plugin.ApiCallStats.recordRefreshComplete();
        Plugin.ApiCallStats.recordRefreshComplete();
        compare(Plugin.ApiCallStats.totalRefreshCount, 1);
        compare(Plugin.ApiCallStats.lastSessionCalls, testCase.refreshCallCount);
    }

    function test_expiredHourlyRecordsDoNotEraseLifetimeTotals() {
        Plugin.ApiCallStats.resetSession();
        Plugin.ApiCallStats.recordCalls(testCase.sampleCallCount);
        Plugin.ApiCallStats.recordRefreshComplete();
        let expired = Date.now() - Plugin.PluginConstants.statsOneHourWindowMs - PluginJsConstants.millisecondsPerSecond;
        Plugin.ApiCallStats._timestamps = [expired, expired];
        Plugin.ApiCallStats._hourlyRefreshes = [{
            "ms": expired,
            "calls": testCase.sampleCallCount,
            "durationMs": testCase.simulatedRefreshDurationMs
        }];
        Plugin.ApiCallStats._prune();
        compare(Plugin.ApiCallStats.lastHourCalls, 0);
        compare(Plugin.ApiCallStats.lastHourRefreshCount, 0);
        compare(Plugin.ApiCallStats.totalCalls, 2);
        compare(Plugin.ApiCallStats.totalRefreshCount, 1);
    }

    // The prune timer runs only while statistics entries wait to expire, so an idle statistics object keeps no timer going.
    function test_pruneTimerRunsOnlyWhileEntriesWait() {
        compare(Plugin.ApiCallStats._pruneTimer.running, false);
        Plugin.ApiCallStats.resetSession();
        Plugin.ApiCallStats.recordCalls(testCase.sampleCallCount);
        compare(Plugin.ApiCallStats._pruneTimer.running, true);
        let expired = Date.now() - Plugin.PluginConstants.statsOneHourWindowMs - PluginJsConstants.millisecondsPerSecond;
        Plugin.ApiCallStats._timestamps = [expired, expired];
        Plugin.ApiCallStats._prune();
        compare(Plugin.ApiCallStats.lastHourCalls, 0);
        compare(Plugin.ApiCallStats.totalCalls, 2);
        compare(Plugin.ApiCallStats._pruneTimer.running, false);
    }

    function test_lifetimeDurationDoesNotOverflowA32BitInteger() {
        Plugin.ApiCallStats._totalDurationMs = testCase.largeLifetimeDurationMs;
        Plugin.ApiCallStats.resetSession();
        Plugin.ApiCallStats._refreshStartMs = Date.now() - testCase.simulatedRefreshDurationMs;
        Plugin.ApiCallStats.recordRefreshComplete();
        verify(Plugin.ApiCallStats._totalDurationMs >= testCase.largeLifetimeDurationMs + testCase.simulatedRefreshDurationMs);
        verify(Plugin.ApiCallStats.totalAvgDurationSeconds > 0);
    }

    function test_refreshStartKeepsFullEpochTimestamp() {
        Plugin.ApiCallStats.resetSession();
        verify(Math.abs(Plugin.ApiCallStats._refreshStartMs - Date.now()) < PluginJsConstants.millisecondsPerSecond);
        Plugin.ApiCallStats.recordCalls(testCase.refreshCallCount);
        Plugin.ApiCallStats.recordRefreshComplete();
        compare(Plugin.ApiCallStats.lastSessionCalls, testCase.refreshCallCount);
        compare(Plugin.ApiCallStats.lastSessionSleepDetected, false);
        verify(Plugin.ApiCallStats.totalRefreshCount > 0);
    }

    function test_settingsShowCallsDuringAndAfterARefresh() {
        let view = createTemporaryObject(statsView, testCase);
        verify(view);
        compare(view.rows[1].calls, "-");
        Plugin.ApiCallStats.resetSession();
        Plugin.ApiCallStats.recordCalls(testCase.settingsCallCount);
        compare(view.rows[1].calls, String(testCase.settingsCallCount));
        compare(view.rows[2].calls, String(testCase.settingsCallCount));
        compare(findChild(view, "apiStatsCalls-Last hour").text, String(testCase.settingsCallCount));
        compare(findChild(view, "apiStatsCalls-All time").text, String(testCase.settingsCallCount));
        Plugin.ApiCallStats._refreshStartMs = Date.now() - testCase.simulatedRefreshDurationMs;
        Plugin.ApiCallStats.recordRefreshComplete();
        compare(view.rows[0].calls, String(testCase.settingsCallCount));
        compare(view.rows[1].refreshes, "1");
        compare(view.rows[2].refreshes, "1");
        verify(Plugin.ApiCallStats.lastSessionDurationSeconds >= testCase.simulatedRefreshDurationMs / PluginJsConstants.millisecondsPerSecond);
        verify(Plugin.ApiCallStats.lastSessionDurationSeconds < 2);
        verify(view.rows[0].average !== "-");
        verify(view.rows[1].average !== "-");
        verify(view.rows[2].average !== "-");
        compare(findChild(view, "apiStatsCalls-Last refresh").text, String(testCase.settingsCallCount));
        compare(findChild(view, "apiStatsDuration-Last refresh").text, view.rows[0].average);
    }

    function test_sleepSkipsDurationButKeepsRecordedCallsVisible() {
        let view = createTemporaryObject(statsView, testCase);
        Plugin.ApiCallStats.resetSession();
        Plugin.ApiCallStats._refreshStartMs = Date.now() - Plugin.PluginConstants.statsMaxReasonableRefreshDurationMs - PluginJsConstants.millisecondsPerSecond;
        Plugin.ApiCallStats.recordCalls(testCase.sampleCallCount);
        Plugin.ApiCallStats.recordRefreshComplete();
        compare(Plugin.ApiCallStats.lastSessionSleepDetected, true);
        compare(Plugin.ApiCallStats.totalRefreshCount, 0);
        compare(view.rows[0].average, "-");
        compare(view.rows[1].calls, String(testCase.sampleCallCount));
        compare(view.rows[2].calls, String(testCase.sampleCallCount));
    }

    function test_statisticsUseOneSharedInstance() {
        compare(Plugin.ApiCallStats, Plugin.ApiCallStats);
    }

    name: "ApiCallStats"

    Component {
        id: statsView

        Plugin.SettingsApiStatsView {
            width: testCase.statsViewWidthPx
        }

    }

}
