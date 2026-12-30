// Settings.test.qml - exercises the real settings page with a late host service.
import "../../../../src/Plugin/QML"
import QtQuick
import QtTest

TestCase {
    id: testCase

    // Size of the settings page, and of the narrower page variant, in pixels.
    readonly property int settingsWidthPx: 520
    readonly property int settingsHeightPx: 1000
    readonly property int narrowSettingsWidthPx: 320
    // Saved values the page must show, and the new values the user chooses.
    readonly property int savedGroupItemLimit: 7
    readonly property int savedPopupHeightUnits: 12
    readonly property int chosenGroupItemLimit: 8
    readonly property int chosenPageLimit: 7
    // Characters after the ghp_ prefix that make a 40-character classic token, the shortest the provider accepts.
    readonly property int tokenBodyLength: 36
    // Pause that lets one keystroke's feedback settle, and the idle pause after which the draft must stay untouched.
    readonly property int keystrokeSettleMs: 50
    readonly property int idleFeedbackWaitMs: 650
    // A cache folder the page is told about, as the settings lookup reports it.
    readonly property string cacheFolderPath: "/home/example/.cache/dms-github-inbox-plugin"

    // Move a slider the way the host control does: it changes its value, then reports the choice.
    function chooseSliderValue(setting, value) {
        let slider = findChild(setting, "settingsSlider");
        slider.value = value;
        slider.sliderValueChanged(value);
    }

    function createSettings() {
        let component = Qt.createComponent("../../../../src/Plugin/QML/Settings.qml");
        compare(component.status, Component.Ready, component.errorString());
        return component.createObject(testCase, {
            "width": settingsWidthPx,
            "height": settingsHeightPx
        });
    }

    function test_lateServiceAttachmentLoadsAndPersistsRealSettingControls() {
        fakePluginService.values = {
            "pollInterval": "300",
            "loadAuthorInfo": false,
            "enableNotifications": true,
            "groupItemLimit": savedGroupItemLimit,
            "popupHeight": savedPopupHeightUnits,
            "titleLines": "3"
        };
        fakePluginService.writes = [];
        let page = createSettings();
        // DMS creates the settings page before attaching its persistence service.
        compare(fakePluginService.writes.length, 0);
        page.pluginService = fakePluginService;
        page.dependenciesChecked = true;
        page.missingDependencies = [];
        verify(page.dependenciesReady);
        let groupLimit = findChild(page, "groupItemLimitSetting");
        let popupHeight = findChild(page, "popupHeightSetting");
        let pollInterval = findChild(page, "pollIntervalSetting");
        let titleLines = findChild(page, "titleLinesSetting");
        let authorInfo = findChild(page, "loadAuthorInfoSetting");
        let notifications = findChild(page, "enableNotificationsSetting");
        let tokenInput = findChild(page, "githubTokenInput");
        let apiCallStats = findChild(page, "apiCallStatsView");
        verify(groupLimit);
        verify(popupHeight);
        verify(pollInterval);
        verify(titleLines);
        verify(authorInfo);
        verify(notifications);
        verify(tokenInput);
        verify(apiCallStats);
        compare(groupLimit.value, savedGroupItemLimit);
        compare(popupHeight.value, savedPopupHeightUnits);
        compare(pollInterval.value, "300");
        compare(titleLines.value, "3");
        compare(authorInfo.value, false);
        compare(notifications.value, true);
        page.tokenValue = "ghp_test_token";
        compare(tokenInput.text, "ghp_test_token");
        fakePluginService.writes = [];
        chooseSliderValue(groupLimit, chosenGroupItemLimit);
        compare(fakePluginService.writes.length, 1);
        compare(fakePluginService.writes[0].pluginId, page.pluginId);
        compare(fakePluginService.writes[0].key, "groupItemLimit");
        compare(fakePluginService.writes[0].value, chosenGroupItemLimit);
        page.destroy();
    }

    // Feedback follows each keystroke while text remains untouched, even after an idle pause.
    function test_liveTokenFeedbackDoesNotModifyDraft() {
        for (let width of [settingsWidthPx, narrowSettingsWidthPx]) {
            let page = createSettings();
            page.width = width;
            page.dependenciesChecked = true;
            page.missingDependencies = [];
            let authentication = findChild(page, "authenticationSettingsSection");
            authentication.expanded = true;
            let input = findChild(page, "githubTokenInput");
            let status = findChild(page, "githubTokenStatus");
            for (let value of ["g", "ghp_", "ghp_short", "  ghp_" + "a".repeat(tokenBodyLength) + "  "]) {
                input.text = value;
                input.textEdited();
                wait(keystrokeSettleMs);
                compare(input.isError, page.tokenValidationError !== "");
                compare(status.text, page.tokenValidationError);
                compare(status.visible, page.tokenValidationError !== "");
                compare(input.text, value);
            }
            wait(idleFeedbackWaitMs);
            compare(input.text, "  ghp_" + "a".repeat(tokenBodyLength) + "  ");
            compare(status.text, "");
            input.editingFinished();
            tryCompare(input, "text", "ghp_" + "a".repeat(tokenBodyLength));
            compare(page.displayedTokenValidationError, "");
            compare(input.isError, false);
            page.destroy();
        }
    }

    function test_pageWaitsForDependenciesAndExplainsMissingCommands() {
        let page = createSettings();
        verify(!page.dependenciesReady);
        page.dependenciesChecked = true;
        page.missingDependencies = ["curl", "jq"];
        verify(!page.dependenciesReady);
        let dependencyStatus = findChild(page, "dependencyStatus");
        verify(dependencyStatus);
        verify(dependencyStatus.text.indexOf("curl, jq") >= 0);
        page.destroy();
    }

    // The cleanup group shows the cache folder as a link: inactive while the folder is unknown, and once known a click opens that folder.
    function test_cacheFolderIsALinkInTheCleanupGroupOnceItIsKnown() {
        fakePluginService.values = ({
        });
        fakePluginService.writes = [];
        let page = createSettings();
        let link = findChild(page, "cacheFolderLink");
        let area = findChild(page, "cacheFolderLinkArea");
        verify(link, "the cleanup group must show the cache folder");
        verifyInSection(link, findChild(page, "cacheSettingsSection"));
        compare(area.enabled, false);
        page.cacheRootPath = cacheFolderPath;
        compare(link.text, cacheFolderPath);
        compare(area.enabled, true);
        compare(fakePluginService.writes.length, 0);
        page.destroy();
    }

    function test_settingsSectionsAndViewControlOrder() {
        fakePluginService.values = ({
        });
        fakePluginService.writes = [];
        let page = createSettings();
        let authentication = findChild(page, "authenticationSettingsSection");
        let behaviour = findChild(page, "behaviourSettingsSection");
        let view = findChild(page, "viewSettingsSection");
        let cleanup = findChild(page, "cacheSettingsSection");
        let statistics = findChild(page, "apiCallStatsView");
        for (let section of [authentication, behaviour, view, cleanup, statistics]) {
            verify(section);
            compare(section.expanded, false);
            section.toggle();
            compare(section.expanded, true);
            section.toggle();
            compare(section.expanded, false);
        }
        compare(authentication.title, "\u2003\u2003Authentication");
        compare(behaviour.title, "\u2003\u2003Behaviour");
        compare(view.title, "\u2003\u2003View Settings");
        compare(cleanup.title, "\u2003\u2003CleanUp");
        compare(statistics.title, "\u2003\u2003API Statistics");
        verifyInSection(findChild(page, "githubTokenInput"), authentication);
        verifyInSection(findChild(page, "pollIntervalSetting"), behaviour);
        verifyInSection(findChild(page, "enableNotificationsSetting"), behaviour);
        for (let name of ["titleLinesSetting", "loadAuthorInfoSetting", "groupItemLimitSetting", "popupHeightSetting"]) verifyInSection(findChild(page, name), view)
        verifyInSection(findChild(page, "clearCacheButton"), cleanup);
        let iconNames = [authentication, behaviour, view, cleanup, statistics].map((section) => {
            return findChild(section.parent, "settingsSectionIcon").name;
        });
        compare(iconNames, ["key", "tune", "visibility", "cleaning_services", "bar_chart"]);
        let controls = findChild(page, "viewSettingsControls");
        compare(controls.children[0].objectName, "titleLinesSetting");
        compare(fakePluginService.writes.length, 0);
        page.destroy();
    }

    function test_slidersShowTheirValueAndSaveOnlyUserChoices() {
        fakePluginService.values = ({
            "fetchPageLimit": 1
        });
        fakePluginService.writes = [];
        let page = createSettings();
        page.pluginService = fakePluginService;
        let setting = findChild(page, "fetchPageLimitSetting");
        let label = findChild(setting, "settingsSliderValue");
        compare(label.text, "1 page");
        compare(findChild(setting, "settingsSlider").upDownKeysStep, false);
        compare(fakePluginService.writes.length, 0);
        chooseSliderValue(setting, chosenPageLimit);
        compare(label.text, "7 pages");
        compare(fakePluginService.writes.length, 1);
        compare(fakePluginService.writes[0].value, chosenPageLimit);
        page.destroy();
    }

    // Invalid edits use the native field error state and a non-secret inline explanation.
    function test_tokenValidationErrorIsShownInline() {
        let page = createSettings();
        page.dependenciesChecked = true;
        page.missingDependencies = [];
        findChild(page, "authenticationSettingsSection").expanded = true;
        let input = findChild(page, "githubTokenInput");
        let status = findChild(page, "githubTokenStatus");
        input.text = "ghp_incomplete";
        input.textEdited();
        compare(input.isError, true);
        input.editingFinished();
        compare(input.isError, true);
        verify(status.visible);
        verify(status.text.indexOf("between 40 and 255") >= 0);
        verify(status.text.indexOf(input.text) < 0);
        input.text = "ghp_" + "a".repeat(tokenBodyLength);
        input.textEdited();
        compare(page.tokenValidationError, "");
        compare(input.isError, false);
        input.editingFinished();
        compare(input.isError, false);
        page.destroy();
    }

    // Controls must remain inside their requested section after native content reparenting.
    function verifyInSection(control, section) {
        verify(control);
        let current = control.parent;
        while (current && current !== section)current = current.parent
        compare(current, section);
    }

    name: "Settings"
    visible: true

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
