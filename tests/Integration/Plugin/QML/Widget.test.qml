// Widget.test.qml - tests the real widget entry point with late host services.
import QtQuick
import QtTest
import qs.Common
import qs.Services

TestCase {
    id: testCase

    // Size of the widget and of the popout it opens, in pixels; the narrower popout width checks the compact insets.
    readonly property int hostWidthPx: 480
    readonly property int hostHeightPx: 800
    readonly property int narrowPopoutWidthPx: 360
    // Update times that order the fixture threads: the done thread is newest, then the kept one, then the fetched one.
    readonly property int doneThreadUpdatedAtMs: 200
    readonly property int keptThreadUpdatedAtMs: 100
    readonly property int fetchedThreadUpdatedAtMs: 50
    // Text and icon sizes given to the bar pills, in pixels.
    readonly property int pillTextSizePx: 22
    readonly property int pillIconSizePx: 32
    property int closeRequests: 0
    property var delegatedAuthorRequests: []
    property var delegatedPreferences: []
    property int refreshRequests: 0
    property var settingsEvents: []

    function createWidget() {
        let component = Qt.createComponent("../../../../src/Plugin/QML/Widget.qml");
        compare(component.status, Component.Ready, component.errorString());
        return component.createObject(testCase, {
            "width": hostWidthPx,
            "height": hostHeightPx,
            "pluginData": ({
            }),
            "workerScriptsEnabled": false
        });
    }

    // Find one of the widget's internal services by a function only it offers.
    function serviceWith(owner, functionName) {
        let service = Array.from(owner.resources).concat(Array.from(owner.children)).find((child) => {
            return typeof child[functionName] === "function";
        });
        verify(service, "Missing service with " + functionName);
        return service;
    }

    // The stall probe has no background work to watch without a token, so it stays stopped.
    function test_stallProbeStaysStoppedWithoutAToken() {
        let widget = createWidget();
        let controller = findChild(widget, "widgetController");
        let probe = findChild(controller, "uiStallProbeTimer");
        verify(probe);
        compare(controller.token, "");
        compare(probe.running, false);
    }

    // The cache keeps a thread until GitHub confirms Done, and each fetch replaces it.
    function test_cacheFollowsConfirmedDoneAndFetchedThreads() {
        let widget = createWidget();
        let controller = findChild(widget, "widgetController");
        let cache = serviceWith(controller, "loadCachedState");
        let operations = serviceWith(controller, "markThreadDone");
        let cachedIds = () => {
            return cache.loadCachedState().messages.map((message) => {
                return message.threadId;
            }).sort();
        };
        widget.inboxMessages = [{
            "threadId": "done",
            "unread": true,
            "updatedAtMs": doneThreadUpdatedAtMs
        }, {
            "threadId": "kept",
            "unread": true,
            "updatedAtMs": keptThreadUpdatedAtMs
        }];
        operations.operationApplied("thread_done", "done", "", []);
        compare(widget.inboxMessages.length, 1);
        compare(cachedIds(), ["done", "kept"]);
        operations.operationApplied("thread_done_sync", "done", "", []);
        compare(cachedIds(), ["kept"]);
        controller._applyFetchedMessages([{
            "threadId": "fetched",
            "unread": false,
            "updatedAtMs": fetchedThreadUpdatedAtMs
        }]);
        compare(cachedIds(), ["fetched"]);
        controller._applyFetchedMessages([]);
        compare(cachedIds(), []);
        widget.destroy();
    }

    // Opening the host popup must immediately expose messages loaded while it was closed.
    function test_openPopupDisplaysCachedMessages() {
        let widget = createWidget();
        let popout = widget.popoutContent.createObject(testCase);
        widget.inboxMessages = [{
            "threadId": "cached-one",
            "unread": true
        }, {
            "threadId": "cached-two",
            "unread": false
        }];
        compare(widget.messagesForView.length, 0);
        popupHost.shouldBeVisible = false;
        popout.parentPopout = popupHost;
        popupHost.shouldBeVisible = true;
        compare(widget.popoutVisible, true);
        compare(widget.messagesForView.length, 2);
        compare(popout.messages.length, 2);
        popupHost.shouldBeVisible = false;
        popupHost.shouldBeVisible = true;
        compare(popout.messages.length, 2);
        popout.destroy();
        widget.destroy();
    }

    function test_popoutRoutesCommandsToServicesAndHostCallbacks() {
        delegatedAuthorRequests = [];
        delegatedPreferences = [];
        closeRequests = 0;
        refreshRequests = 0;
        let widget = createWidget();
        let popout = widget.popoutContent.createObject(testCase);
        popout.preferencesService = fakePreferences;
        popout.authorRequestCallback = function(threadId, url, subjectType) {
            testCase.delegatedAuthorRequests.push([threadId, url, subjectType]);
        };
        popout.closePopoutCallback = function() {
            testCase.closeRequests++;
        };
        popout.refreshCallback = function() {
            testCase.refreshRequests++;
        };
        popout.groupingModeChangedByUser("date");
        popout.participationFilterChangedByUser("yes");
        popout.closeRequested();
        popout.refreshNow();
        popout.requestThreadAuthors("42", "https://api.github.com/repos/owner/repo/pulls/42", "PullRequest");
        compare(delegatedPreferences, ["groupingMode:date", "participationFilter:yes"]);
        compare(closeRequests, 1);
        compare(refreshRequests, 1);
        compare(delegatedAuthorRequests, [["42", "https://api.github.com/repos/owner/repo/pulls/42", "PullRequest"]]);
        popout.destroy();
        widget.destroy();
    }

    // Check the expanded column against the host's padding, not against a screenshot.
    function test_popoutUsesCompactHostInsets() {
        let widget = createWidget();
        let popout = widget.popoutContent.createObject(testCase, {
            "width": hostWidthPx
        });
        let column = findChild(popout, "compactInboxPopout");
        verify(column);
        compare(PopoutMetrics.contentPadding + column.x, Theme.spacingS);
        compare(PopoutMetrics.contentPadding + popout.width - column.x - column.width, Theme.spacingS);
        compare(PopoutMetrics.contentPadding + column.y, Theme.spacingS);
        compare(PopoutMetrics.contentPadding + popout.implicitHeight - column.y - column.implicitHeight, Theme.spacingS);
        popout.width = narrowPopoutWidthPx;
        compare(PopoutMetrics.contentPadding + popout.width - column.x - column.width, Theme.spacingS);
        popout.destroy();
        widget.destroy();
    }

    // The actual button must close the inbox before opening this plugin's settings tab.
    function test_settingsButtonClosesPopupBeforeOpeningPluginSettings() {
        settingsEvents = [];
        PopoutService.settingsModal = settingsModal;
        let widget = createWidget();
        let popout = widget.popoutContent.createObject(testCase, {
            "width": hostWidthPx
        });
        widget._popoutClosed.connect(function() {
            testCase.settingsEvents.push("closed");
        });
        let button = findChild(popout, "openInboxSettingsButton");
        verify(button);
        button.click();
        compare(settingsEvents, ["closed", "plugin:githubInbox"]);
        PopoutService.settingsModal = null;
        popout.destroy();
        widget.destroy();
    }

    function test_widgetPresentationComponentsInstantiate() {
        let widget = createWidget();
        let popout = widget.popoutContent.createObject(testCase);
        let horizontalPill = widget.horizontalBarPill.createObject(testCase);
        let verticalPill = widget.verticalBarPill.createObject(testCase);
        verify(popout);
        verify(horizontalPill);
        verify(verticalPill);
        widget.textSize = pillTextSizePx;
        widget.iconSize = pillIconSizePx;
        compare(horizontalPill.textSize, pillTextSizePx);
        compare(verticalPill.textSize, pillTextSizePx);
        compare(horizontalPill.iconSize, pillIconSizePx);
        compare(verticalPill.iconSize, pillIconSizePx);
        compare(findChild(horizontalPill, "barCountLabel").font.pixelSize, pillTextSizePx);
        compare(findChild(verticalPill, "barCountLabel").font.pixelSize, pillTextSizePx);
        compare(popout.headerText, "GitHub Inbox");
        compare(horizontalPill.vertical, false);
        compare(verticalPill.vertical, true);
        horizontalPill.destroy();
        verticalPill.destroy();
        popout.destroy();
        widget.destroy();
    }

    function test_widgetWaitsForLateHostServiceWithoutReportingAnError() {
        fakePluginService.values = ({
        });
        fakePluginService.writes = [];
        let widget = createWidget();
        compare(widget.errorMessage, "");
        compare(fakePluginService.writes.length, 0);
        widget.pluginService = fakePluginService;
        compare(widget.errorMessage, "");
        compare(widget.providerApi.providerId, "github");
        widget.destroy();
    }

    name: "Widget"

    QtObject {
        id: settingsModal

        function showWithTabName(tabName) {
            testCase.settingsEvents.push(tabName);
        }

    }

    QtObject {
        id: popupHost

        property bool shouldBeVisible: false
    }

    QtObject {
        id: fakePreferences

        function setGroupingMode(value) {
            testCase.delegatedPreferences = testCase.delegatedPreferences.concat(["groupingMode:" + value]);
        }

        function setParticipationFilter(value) {
            testCase.delegatedPreferences = testCase.delegatedPreferences.concat(["participationFilter:" + value]);
        }

        function setReadFilter(value) {
            testCase.delegatedPreferences = testCase.delegatedPreferences.concat(["readFilter:" + value]);
        }

    }

    QtObject {
        id: fakePluginService

        property var values: ({
        })
        property var writes: []

        signal pluginDataChanged(string pluginId)

        function loadPluginData(pluginId, key, fallbackValue) {
            return values[key] === undefined ? fallbackValue : values[key];
        }

        function savePluginData(pluginId, key, value) {
            let nextValues = Object.assign({
            }, values);
            nextValues[key] = value;
            values = nextValues;
            writes = writes.concat([{
                "pluginId": pluginId,
                "key": key,
                "value": value
            }]);
        }

    }

}
