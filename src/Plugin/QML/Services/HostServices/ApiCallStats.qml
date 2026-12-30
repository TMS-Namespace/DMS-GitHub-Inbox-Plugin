// ApiCallStats.qml --- Singleton for tracking provider API call statistics.
// Workers and widget refresh accounting write statistics; the settings view reads them.
pragma Singleton

import "../.."
import QtQuick

QtObject {
    // lifetime ms sum across completed refreshes
    // -- Private -------------------------------------------------------------
    // -- Public API ----------------------------------------------------------

    id: stats

    // Milliseconds in one tenth of a second; durations are rounded to this step before they are shown in seconds.
    readonly property int millisecondsPerTenthSecond: 100
    // Tenths in one second, used with the rounding step above to show one decimal place.
    readonly property int tenthsPerSecond: 10
    property var _hourlyRefreshes: [] // [{ms, calls, durationMs}] within last hour
    property var _pruneTimer
    property real _refreshStartMs: 0
    // -- Private state -------------------------------------------------------
    property var _timestamps: []
    // one entry per API call (ms)
    property real _totalDurationMs: 0
    property real lastHourAvgDurationSeconds: 0
    // -- Last-hour window ----------------------------------------------------
    property int lastHourCalls: 0
    property int lastHourRefreshCount: 0
    // -- Last completed refresh snapshot -------------------------------------
    property int lastSessionCalls: 0
    property real lastSessionDurationSeconds: 0
    property bool lastSessionSleepDetected: false
    // -- Current in-progress session -----------------------------------------
    property int sessionCalls: 0
    property real totalAvgDurationSeconds: 0
    // -- All-time totals -----------------------------------------------------
    property int totalCalls: 0
    property int totalRefreshCount: 0

    // Keep only statistics inside the configured UTC retention window.
    function _prune() {
        if (!PluginConstants.apiCallStatsEnabled)
            return ;

        let cutoff = Date.now() - PluginConstants.statsOneHourWindowMs; // 1 hour in ms
        // API-call timestamp window
        let timestamps = _timestamps;
        let i = 0;
        while (i < timestamps.length && timestamps[i] < cutoff)i++
        if (i > 0)
            _timestamps = timestamps.slice(i);

        lastHourCalls = _timestamps.length;
        // Per-refresh hourly window
        let hourlyRefreshList = _hourlyRefreshes;
        let j = 0;
        while (j < hourlyRefreshList.length && hourlyRefreshList[j].ms < cutoff)j++
        if (j > 0)
            _hourlyRefreshes = hourlyRefreshList.slice(j);

        lastHourRefreshCount = _hourlyRefreshes.length;
        if (lastHourRefreshCount > 0) {
            let sum = 0;
            for (let index = 0; index < _hourlyRefreshes.length; index++) sum += _hourlyRefreshes[index].durationMs
            lastHourAvgDurationSeconds = Math.round(sum / lastHourRefreshCount / stats.millisecondsPerTenthSecond) / stats.tenthsPerSecond;
        } else {
            lastHourAvgDurationSeconds = 0;
        }
        totalAvgDurationSeconds = (totalRefreshCount > 0) ? Math.round(_totalDurationMs / totalRefreshCount / stats.millisecondsPerTenthSecond) / stats.tenthsPerSecond : 0;
    }

    // Record `count` API calls that just fired.
    function recordCalls(count) {
        if (!PluginConstants.apiCallStatsEnabled)
            return ;

        let callCount = (count > 0) ? count : 1;
        totalCalls += callCount;
        sessionCalls += callCount;
        let now = Date.now();
        let timestamps = _timestamps.slice();
        for (let i = 0; i < callCount; i++) timestamps.push(now)
        _timestamps = timestamps;
        _prune();
    }

    // Call once when a refresh cycle fully completes (success or error).
    function recordRefreshComplete() {
        if (!PluginConstants.apiCallStatsEnabled || _refreshStartMs <= 0)
            return ;

        let durationMs = (_refreshStartMs > 0) ? Math.max(0, Date.now() - _refreshStartMs) : 0;
        // If the measured duration exceeds the reasonable maximum the machine
        // was almost certainly suspended mid-refresh; skip duration accounting
        // so sleep time never inflates the averages.
        let sleepDetected = durationMs > PluginConstants.statsMaxReasonableRefreshDurationMs;
        lastSessionCalls = sessionCalls;
        lastSessionSleepDetected = sleepDetected;
        lastSessionDurationSeconds = sleepDetected ? 0 : Math.round(durationMs / stats.millisecondsPerTenthSecond) / stats.tenthsPerSecond;
        if (!sleepDetected) {
            let now = Date.now();
            let hourlyRefreshList = _hourlyRefreshes.slice();
            hourlyRefreshList.push({
                "ms": now,
                "calls": sessionCalls,
                "durationMs": durationMs
            });
            _hourlyRefreshes = hourlyRefreshList;
            totalRefreshCount += 1;
            _totalDurationMs += durationMs;
        }
        _refreshStartMs = 0;
        _prune();
    }

    // Call at the very start of each fetchNotifications().
    function resetSession() {
        if (!PluginConstants.apiCallStatsEnabled)
            return ;

        sessionCalls = 0;
        _refreshStartMs = Date.now();
    }

    // Prune on a timer only while entries wait to expire; with nothing recorded there is nothing to prune.
    _pruneTimer: Timer {
        interval: PluginConstants.statsHourlyPruneIntervalMs
        repeat: true
        running: PluginConstants.apiCallStatsEnabled && (stats._timestamps.length > 0 || stats._hourlyRefreshes.length > 0)
        onTriggered: stats._prune()
    }

}
