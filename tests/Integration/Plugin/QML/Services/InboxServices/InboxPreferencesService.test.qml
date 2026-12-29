// InboxPreferencesService.test.qml - tests preference normalization and persistence.
import "../../../../../../src/Plugin/QML"
import QtQuick
import QtTest

TestCase {
    // A page limit far above every provider maximum, so the test sees it clamped down.
    readonly property int oversizedPageLimitInput: 500
    // Number of preference setters called in the persistence scenario, each writing one value.
    readonly property int preferenceChangeCount: 3

    function init() {
        fakePluginService.writes = [];
    }

    function test_fetchPageLimitDefaultsAndStaysInRange() {
        preferences.pluginData = ({
        });
        compare(preferences.fetchPageLimit, ProvidersManager.activeProperties.defaultPageLimit);
        preferences.pluginData = ({
            "fetchPageLimit": oversizedPageLimitInput
        });
        compare(preferences.fetchPageLimit, ProvidersManager.activeProperties.maximumPageLimit);
        preferences.pluginData = ({
            "fetchPageLimit": 0
        });
        compare(preferences.fetchPageLimit, 1);
    }

    function test_invalidPluginDataUsesSafeDefaultsAndClampsNumbers() {
        preferences.pluginData = ({
            "groupItemLimit": "999",
            "groupingMode": "unknown",
            "participationFilter": "maybe",
            "popupHeight": "bad",
            "readFilter": "YES",
            "titleLines": "0"
        });
        compare(preferences.groupItemLimit, PluginConstants.maxGroupItemLimit);
        compare(preferences.groupingMode, "repo");
        compare(preferences.participationFilter, "both");
        compare(preferences.popupHeightUnits, PluginConstants.defaultPopupHeightUnits);
        compare(preferences.readFilter, "yes");
        compare(preferences.titleLines, 1);
    }

    function test_userPreferenceChangesAreNormalizedAndPersisted() {
        preferences.setGroupingMode("date");
        preferences.setParticipationFilter("YES");
        preferences.setReadFilter("invalid");
        compare(preferences.groupingMode, "date");
        compare(preferences.participationFilter, "yes");
        compare(preferences.readFilter, "both");
        compare(fakePluginService.writes.length, preferenceChangeCount);
        compare(fakePluginService.writes[0].key, "groupingMode");
        compare(fakePluginService.writes[0].value, "date");
        compare(fakePluginService.writes[1].value, "yes");
        compare(fakePluginService.writes[2].value, "both");
    }

    name: "InboxPreferencesService"

    QtObject {
        id: fakePluginService

        property var writes: []

        function savePluginData(pluginId, key, value) {
            writes = writes.concat([{
                "pluginId": pluginId,
                "key": key,
                "value": value
            }]);
        }

    }

    InboxPreferencesService {
        id: preferences

        pluginData: ({
        })
        pluginService: fakePluginService
    }

}
