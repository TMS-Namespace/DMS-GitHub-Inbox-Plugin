// InboxRefreshCoordinator.test.qml - tests inbox refresh scheduling rules.
import "../../../../../../src/Plugin/QML"
import QtQuick
import QtTest

TestCase {
    id: testCase

    property int fetchCount: 0
    property bool lastFetchWasManual: false
    property int missingTokenRequests: 0
    // Poll interval in milliseconds given to the coordinator under test (two minutes, the GitHub default).
    readonly property int testPollIntervalMs: 120000
    // Saved poll interval that differs from the current setting, so the restored schedule must be ignored.
    readonly property int changedPollIntervalMs: 60000
    // Clock value in milliseconds passed to restoreSchedule, which keeps the restore scenarios deterministic.
    readonly property int restoreNowMs: 200000
    // Cache timestamp 10 seconds before restoreNowMs, so the cached schedule is still running.
    readonly property int restoreFreshTimestampMs: 190000
    // Cache timestamp that is far older than one poll interval, so the schedule has expired.
    readonly property int restoreExpiredTimestampMs: 10000
    // Cache timestamp after restoreNowMs, which is invalid because it lies in the future.
    readonly property int restoreFutureTimestampMs: 210000
    // Delay left for the fresh cache timestamp: the poll interval minus its 10 second age.
    readonly property int restoreFreshRemainingDelayMs: 110000

    // Each scenario starts with idle work and no deferred refresh from an earlier test.
    function init() {
        coordinator.token = "token";
        coordinator.isRefreshBusy = false;
        coordinator.popoutVisible = false;
        coordinator.refreshAfterPopoutClose = false;
        coordinator.scheduledDelayMs = 0;
        fetchCount = 0;
    }

    function test_manualRefreshReportsMissingToken() {
        missingTokenRequests = 0;
        coordinator.token = "";
        coordinator.refreshNow();
        compare(missingTokenRequests, 1);
    }

    function test_refreshIsDeferredUntilPopoutCloses() {
        fetchCount = 0;
        coordinator.token = "token";
        coordinator.popoutVisible = true;
        coordinator.requestFetch(false);
        compare(fetchCount, 0);
        verify(coordinator.refreshAfterPopoutClose);
        verify(coordinator.resumeAfterPopoutClose());
        verify(!coordinator.refreshAfterPopoutClose);
    }

    function test_refreshRunsOnlyWhenIdleAndTokenExists() {
        fetchCount = 0;
        coordinator.token = "token";
        coordinator.popoutVisible = false;
        coordinator.isRefreshBusy = true;
        coordinator.requestFetch(false);
        compare(fetchCount, 0);
        coordinator.isRefreshBusy = false;
        coordinator.requestFetch(false);
        compare(fetchCount, 1);
        compare(lastFetchWasManual, false);
        coordinator.requestFetch(true);
        compare(fetchCount, 2);
        compare(lastFetchWasManual, true);
    }

    function test_restoreSchedule(data) {
        coordinator.restoreSchedule(data.timestamp, data.interval, testCase.restoreNowMs);
        compare(fetchCount, data.delay ? 0 : 1);
        compare(coordinator.scheduledDelayMs, data.delay || coordinator.pollIntervalMs);
        // An explicit refresh is never held back by a restored startup delay.
        coordinator.refreshNow();
        compare(lastFetchWasManual, true);
    }

    function test_restoreSchedule_data() {
        return [{
            "tag": "fresh",
            "timestamp": testCase.restoreFreshTimestampMs,
            "interval": testCase.testPollIntervalMs,
            "delay": testCase.restoreFreshRemainingDelayMs
        }, {
            "tag": "expired",
            "timestamp": testCase.restoreExpiredTimestampMs,
            "interval": testCase.testPollIntervalMs,
            "delay": 0
        }, {
            "tag": "future",
            "timestamp": testCase.restoreFutureTimestampMs,
            "interval": testCase.testPollIntervalMs,
            "delay": 0
        }, {
            "tag": "missing",
            "timestamp": 0,
            "interval": testCase.testPollIntervalMs,
            "delay": 0
        }, {
            "tag": "settingsChanged",
            "timestamp": testCase.restoreFreshTimestampMs,
            "interval": testCase.changedPollIntervalMs,
            "delay": 0
        }];
    }

    name: "InboxRefreshCoordinator"

    QtObject {
        id: fakeFetchService

        property bool isLoading: false

        function cancel() {
        }

        function fetch(manual) {
            testCase.fetchCount++;
            testCase.lastFetchWasManual = manual;
        }

    }

    QtObject {
        id: fakeAuthorWorker

        property bool isBusy: false
        property var requestQueue: []
        property int requestsInFlight: 0

        function resetState() {
        }

    }

    QtObject {
        id: fakeCacheCoordinator

        property bool isDownloadingAvatars: false

        function resetAvatarDownloads() {
        }

    }

    QtObject {
        id: fakeOperations

        property bool isBusy: false

        function resetState() {
        }

    }

    QtObject {
        id: fakeEnrichmentService

        function cancelBackgroundEnrichment() {
        }

        function cancelPendingScans() {
        }

    }

    InboxRefreshCoordinator {
        id: coordinator

        authorWorker: fakeAuthorWorker
        automaticScheduling: false
        cacheCoordinator: fakeCacheCoordinator
        enrichmentService: fakeEnrichmentService
        fetchService: fakeFetchService
        operations: fakeOperations
        pollIntervalMs: testCase.testPollIntervalMs
        onMissingTokenRequested: testCase.missingTokenRequests++
    }

}
