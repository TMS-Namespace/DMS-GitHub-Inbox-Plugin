// InboxPreferencesService.test.qml - tests preference normalization and persistence.
import "../../../../../../src/Plugin/JS/Contracts/Automation/AutoMarkAction.js" as AutoMarkAction
import "../../../../../../src/Plugin/JS/Contracts/Automation/AutoMarkOperator.js" as AutoMarkOperator
import "../../../../../../src/Plugin/JS/Contracts/Automation/AutoMarkProblem.js" as AutoMarkProblem
import "../../../../../../src/Plugin/QML"
import QtQuick
import QtTest

TestCase {
    // A page limit far above every provider maximum, so the test sees it clamped down.
    readonly property int oversizedPageLimitInput: 500
    // Number of preference setters called in the persistence scenario, each writing one value.
    readonly property int preferenceChangeCount: 3
    // A day count far above the age condition range, so the test sees it clamped down.
    readonly property int oversizedAgeDays: 5000
    // A scope age in days far above its range, so the test sees it clamped down.
    readonly property int oversizedScopeAgeDays: 5000
    // A first-message count far above its range, so the test sees it clamped down.
    readonly property int oversizedFirstCount: 500
    // A count condition used by the consistency rules.
    readonly property int countAboveForProblem: 5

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

    // The report of taken messages is shown by default, and a saved choice to hide it is kept.
    function test_autoMarkReportIsOnByDefaultAndKeepsASavedChoice() {
        preferences.pluginData = ({
        });
        compare(preferences.autoMarkReportEnabled, true);
        preferences.pluginData = ({
            "autoMarkReportEnabled": false
        });
        compare(preferences.autoMarkReportEnabled, false);
    }

    function test_autoMarkIsOffByDefaultWithTheSettingDefaults() {
        preferences.pluginData = ({
        });
        compare(preferences.autoMarkEnabled, false);
        compare(preferences.autoMarkPolicy.enabled, false);
        compare(preferences.autoMarkAction, AutoMarkAction.Done);
        compare(preferences.autoMarkTriggerAgeDays, PluginConstants.defaultAutoMarkTriggerAgeDays);
        compare(preferences.autoMarkTriggerCountAbove, PluginConstants.defaultAutoMarkTriggerCountAbove);
        compare(preferences.autoMarkTriggerMatch, AutoMarkOperator.Or);
        compare(preferences.autoMarkScopeAgeDays, PluginConstants.defaultAutoMarkScopeAgeDays);
        compare(preferences.autoMarkScopeFirstCount, PluginConstants.defaultAutoMarkScopeFirstCount);
        compare(preferences.autoMarkScopeMatch, AutoMarkOperator.Or);
        compare(preferences.autoMarkProblems.length, 0);
    }

    function test_autoMarkNumbersStayInTheirRangesAndChoicesAreNormalized() {
        preferences.pluginData = ({
            "autoMarkAction": "unread",
            "autoMarkScopeFirstCount": "0",
            "autoMarkScopeAgeDays": oversizedScopeAgeDays,
            "autoMarkScopeMatch": "sometimes",
            "autoMarkTriggerAgeDays": oversizedAgeDays,
            "autoMarkTriggerCountAbove": "1",
            "autoMarkTriggerMatch": "and"
        });
        compare(preferences.autoMarkTriggerAgeDays, PluginConstants.maxAutoMarkTriggerAgeDays);
        compare(preferences.autoMarkTriggerCountAbove, PluginConstants.minAutoMarkTriggerCountAbove);
        compare(preferences.autoMarkTriggerMatch, AutoMarkOperator.And);
        compare(preferences.autoMarkScopeAgeDays, PluginConstants.maxAutoMarkScopeAgeDays);
        compare(preferences.autoMarkScopeFirstCount, PluginConstants.minAutoMarkScopeFirstCount);
        compare(preferences.autoMarkScopeMatch, AutoMarkOperator.Or);
        compare(preferences.autoMarkAction, AutoMarkAction.Done);
        preferences.pluginData = ({
            "autoMarkScopeFirstCount": oversizedFirstCount
        });
        compare(preferences.autoMarkScopeFirstCount, PluginConstants.maxAutoMarkScopeFirstCount);
        preferences.pluginData = ({
            "autoMarkAction": AutoMarkAction.Done
        });
        compare(preferences.autoMarkAction, AutoMarkAction.Done);
        compare(preferences.autoMarkPolicy.action, AutoMarkAction.Done);
    }

    function test_autoMarkProblemsFollowTheConditionsAndOptionsThatAreOn() {
        preferences.pluginData = ({
            "autoMarkEnabled": true,
            "autoMarkTriggerAgeEnabled": false,
            "autoMarkTriggerCountEnabled": false
        });
        compare(preferences.autoMarkProblems.length, 1);
        compare(preferences.autoMarkProblems[0], AutoMarkProblem.NoTrigger);
        preferences.pluginData = ({
            "autoMarkEnabled": true,
            "autoMarkScopeFirstEnabled": false,
            "autoMarkScopeAgeEnabled": false
        });
        compare(preferences.autoMarkProblems.length, 1);
        compare(preferences.autoMarkProblems[0], AutoMarkProblem.NoScope);
        preferences.pluginData = ({
            "autoMarkEnabled": true,
            "autoMarkScopeFirstEnabled": false,
            "autoMarkScopeAgeEnabled": false,
            "autoMarkTriggerAgeEnabled": false,
            "autoMarkTriggerCountEnabled": false
        });
        compare(preferences.autoMarkProblems.length, 2);
    }

    function test_autoMarkAgeOptionAloneIsAValidScope() {
        preferences.pluginData = ({
            "autoMarkEnabled": true,
            "autoMarkScopeFirstEnabled": false,
            "autoMarkTriggerCountAbove": countAboveForProblem,
            "autoMarkScopeAgeDays": oversizedScopeAgeDays
        });
        compare(preferences.autoMarkProblems.length, 0);
        compare(preferences.autoMarkPolicy.scopeAgeDays, PluginConstants.maxAutoMarkScopeAgeDays);
    }

    function test_autoMarkBothScopeOptionsWithAndAreValid() {
        preferences.pluginData = ({
            "autoMarkEnabled": true,
            "autoMarkScopeMatch": AutoMarkOperator.And,
            "autoMarkScopeAgeEnabled": true,
            "autoMarkScopeFirstEnabled": true,
            "autoMarkTriggerCountAbove": countAboveForProblem
        });
        compare(preferences.autoMarkProblems.length, 0);
        compare(preferences.autoMarkPolicy.scopeMatch, AutoMarkOperator.And);
    }

    function test_autoMarkTriggerOperatorIsKeptWithAnAgeConditionAndCount() {
        preferences.pluginData = ({
            "autoMarkEnabled": true,
            "autoMarkTriggerMatch": AutoMarkOperator.And,
            "autoMarkTriggerCountAbove": countAboveForProblem,
            "autoMarkScopeFirstEnabled": false
        });
        compare(preferences.autoMarkProblems.length, 0);
        compare(preferences.autoMarkPolicy.triggerMatch, AutoMarkOperator.And);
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
