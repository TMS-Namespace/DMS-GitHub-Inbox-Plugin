// SettingsAutomationView.test.qml - checks the Automation group: its defaults, its on or off switch that opens it, the Conditions and Action groups, the validation text and the controls that save.
import "../../../../../../../src/Plugin/JS/Contracts/Automation/AutoMarkAction.js" as AutoMarkAction
import "../../../../../../../src/Plugin/JS/Contracts/Automation/AutoMarkOperator.js" as AutoMarkOperator
import "../../../../../../../src/Plugin/JS/Contracts/Automation/AutoMarkProblem.js" as AutoMarkProblem
import "../../../../../../../src/Plugin/QML"
import QtQuick
import QtTest

TestCase {
    id: testCase

    // Width of the host page in pixels, wide enough for the labels.
    readonly property int pageWidthPx: 420
    // The age range the user asked for, in days.
    readonly property int oldestAgeRangeMinDays: 1
    readonly property int oldestAgeRangeMaxDays: 300
    // Saved values loaded into the sliders of the conditions and of the scope.
    readonly property int countAboveSaved: 5
    readonly property int scopeAgeDaysSaved: 6
    readonly property int firstCountSaved: 4
    // Values the user picks while the page is open.
    readonly property int chosenCountAbove: 7
    readonly property int chosenAgeDays: 42
    readonly property int chosenScopeAgeDays: 9
    // The scope age range the user asked for, in days.
    readonly property int scopeAgeRangeMinDays: 1
    readonly property int scopeAgeRangeMaxDays: 60

    // Load the saved values of every control in the view, as the host page does when it attaches its settings.
    function reloadSettings(view) {
        view.loadValue();
    }

    // The slider inside the named setting control, which holds the value the user sees.
    function sliderOf(view, settingName) {
        return findChild(findChild(view, settingName), "settingsSlider");
    }

    // Every object under the view, depth first, in the order the page writes them, which is the order the user reads them from top to bottom.
    // The order is taken from the tree rather than from measured positions, so it does not depend on how the layout has placed the controls.
    function readingOrder(item, items) {
        for (let child of item.children) {
            items.push(child);
            readingOrder(child, items);
        }
        return items;
    }

    // The place of a control in the reading order of the page, so two controls can be compared.
    function readingIndex(view, control) {
        return readingOrder(view, []).indexOf(control);
    }

    // Build the settings view under a host page that saves and loads plugin values, as the real settings page does.
    function createAutomationView(savedValues) {
        let host = hostComponent.createObject(testCase, {
            "stored": savedValues
        });
        verify(host, "The host page did not start");
        let component = Qt.createComponent("../../../../../../../src/Plugin/QML/Views/SettingsViews/Automation/SettingsAutomationView.qml");
        compare(component.status, Component.Ready, component.errorString());
        let view = component.createObject(host, {
            "width": pageWidthPx
        });
        verify(view, "The automation view did not start");
        // The host page loads every control's saved value once it has attached its settings, as it does here.
        reloadSettings(view);
        // The Automation group is open on the page, as the user sees it, because a collapsed section disables its controls.
        findChild(view, "automationSettingsSection").expanded = true;
        // Let the layout place every control, so their positions on the page are known.
        wait(0);
        return {
            "host": host,
            "view": view
        };
    }

    // The group is off until the user turns it on, so it stays closed and its conditions show as disabled.
    function test_automationStartsOffAndClosedWithItsConditionsDisabled() {
        let page = createAutomationView({
        });
        let section = findChild(page.view, "autoMarkEnabledSetting");
        compare(section.value, PluginConstants.defaultAutoMarkEnabled);
        compare(section.value, false);
        compare(section.expanded, false);
        compare(findChild(page.view, "autoMarkTriggerAgeSetting").enabled, false);
        compare(findChild(page.view, "autoMarkActionSetting").value, AutoMarkAction.Done);
        compare(findChild(page.view, "autoMarkProblemText"), null);
        page.view.destroy();
        page.host.destroy();
    }

    // Turning the switch on saves the choice and opens the group, so its conditions and action are at hand.
    function test_turningAutoMarkingOnSavesAndOpensTheGroup() {
        let page = createAutomationView({
        });
        let section = findChild(page.view, "autoMarkEnabledSetting");
        findChild(section, "settingsToggleSectionSwitch").toggled(true);
        compare(page.host.stored.autoMarkEnabled, true);
        compare(section.value, true);
        compare(section.expanded, true);
        compare(findChild(page.view, "autoMarkTriggerAgeSetting").enabled, true);
        page.view.destroy();
        page.host.destroy();
    }

    // A click on the group's header opens and closes it without saving anything.
    function test_clickingTheHeaderOpensAndClosesTheGroup() {
        let page = createAutomationView({
        });
        let section = findChild(page.view, "autoMarkEnabledSetting");
        let header = findChild(section, "settingsToggleSectionHeader");
        header.clicked(null);
        compare(section.expanded, true);
        compare(page.host.stored.autoMarkEnabled, undefined);
        header.clicked(null);
        compare(section.expanded, false);
        page.view.destroy();
        page.host.destroy();
    }

    // A saved inconsistent choice is explained on the page, with the same sentence the rules use.
    function test_savedInconsistentChoiceIsExplained() {
        let page = createAutomationView({
            "autoMarkEnabled": true,
            "autoMarkTriggerAgeEnabled": false,
            "autoMarkTriggerCountEnabled": false
        });
        let problemText = findChild(page.view, "autoMarkProblemText");
        verify(problemText, "the page must explain that no condition is on");
        compare(problemText.text, AutoMarkProblem.label(AutoMarkProblem.NoTrigger));
        page.view.destroy();
        page.host.destroy();
    }

    // Turning off both kinds of messages to mark is explained on the page.
    function test_noMessagesToMarkIsExplained() {
        let page = createAutomationView({
            "autoMarkEnabled": true,
            "autoMarkScopeAgeEnabled": false,
            "autoMarkScopeFirstEnabled": false
        });
        let problemText = findChild(page.view, "autoMarkProblemText");
        verify(problemText, "the page must explain that no message is chosen");
        compare(problemText.text, AutoMarkProblem.label(AutoMarkProblem.NoScope));
        page.view.destroy();
        page.host.destroy();
    }

    // The sliders of the conditions and of the scope load their saved values, and a consistent choice shows no explanation.
    function test_slidersLoadTheirSavedValuesWithoutAnExplanation() {
        let page = createAutomationView({
            "autoMarkEnabled": true,
            "autoMarkTriggerCountAbove": countAboveSaved,
            "autoMarkScopeAgeDays": scopeAgeDaysSaved,
            "autoMarkScopeFirstCount": firstCountSaved
        });
        compare(sliderOf(page.view, "autoMarkTriggerCountAboveSetting").value, countAboveSaved);
        compare(sliderOf(page.view, "autoMarkScopeAgeDaysSetting").value, scopeAgeDaysSaved);
        compare(sliderOf(page.view, "autoMarkScopeFirstCountSetting").value, firstCountSaved);
        compare(findChild(page.view, "autoMarkProblemText"), null);
        page.view.destroy();
        page.host.destroy();
    }

    // The older-than slider of the scope keeps the range of days the user asked for, and saves the day the user picks.
    function test_scopeOlderThanSliderHasItsRangeAndSavesChosenDays() {
        let page = createAutomationView({
            "autoMarkEnabled": true
        });
        let ageSetting = findChild(page.view, "autoMarkScopeAgeDaysSetting");
        compare(ageSetting.unit, "day");
        compare(ageSetting.minimum, scopeAgeRangeMinDays);
        compare(ageSetting.maximum, scopeAgeRangeMaxDays);
        let slider = sliderOf(page.view, "autoMarkScopeAgeDaysSetting");
        slider.value = chosenScopeAgeDays;
        slider.sliderValueChanged(chosenScopeAgeDays);
        compare(page.host.stored.autoMarkScopeAgeDays, chosenScopeAgeDays);
        page.view.destroy();
        page.host.destroy();
    }

    // The older-than slider keeps the range the user asked for, and saves the value the user picks.
    function test_olderThanSliderHasItsRangeAndSavesChosenDays() {
        let page = createAutomationView({
            "autoMarkEnabled": true
        });
        let ageSetting = findChild(page.view, "autoMarkTriggerAgeDaysSetting");
        compare(ageSetting.minimum, oldestAgeRangeMinDays);
        compare(ageSetting.maximum, oldestAgeRangeMaxDays);
        let slider = findChild(ageSetting, "settingsSlider");
        slider.value = chosenAgeDays;
        slider.sliderValueChanged(chosenAgeDays);
        compare(page.host.stored.autoMarkTriggerAgeDays, chosenAgeDays);
        page.view.destroy();
        page.host.destroy();
    }

    // Picking Read as the action saves it, and a saved And operator is loaded into both Operator selections.
    function test_actionAndOperatorChoicesSaveAndLoad() {
        let page = createAutomationView({
            "autoMarkEnabled": true,
            "autoMarkTriggerMatch": AutoMarkOperator.And,
            "autoMarkScopeMatch": AutoMarkOperator.And
        });
        compare(findChild(page.view, "autoMarkTriggerMatchSetting").value, AutoMarkOperator.And);
        compare(findChild(page.view, "autoMarkScopeMatchSetting").value, AutoMarkOperator.And);
        let action = findChild(page.view, "autoMarkActionSetting");
        action.value = AutoMarkAction.Read;
        compare(page.host.stored.autoMarkAction, AutoMarkAction.Read);
        page.view.destroy();
        page.host.destroy();
    }

    // Choosing a new count saves it and clears the explanation of an inconsistent choice.
    function test_countSliderSavesChosenValueAndClearsTheExplanation() {
        let page = createAutomationView({
            "autoMarkEnabled": true,
            "autoMarkTriggerAgeEnabled": false,
            "autoMarkTriggerCountEnabled": false
        });
        verify(findChild(page.view, "autoMarkProblemText"));
        findChild(page.view, "autoMarkTriggerCountSetting").value = true;
        let slider = sliderOf(page.view, "autoMarkTriggerCountAboveSetting");
        slider.value = chosenCountAbove;
        slider.sliderValueChanged(chosenCountAbove);
        compare(page.host.stored.autoMarkTriggerCountAbove, chosenCountAbove);
        compare(findChild(page.view, "autoMarkProblemText"), null);
        page.view.destroy();
        page.host.destroy();
    }

    // The report switch closes the Action group, is on by default, and saves the choice the user makes.
    function test_reportSwitchEndsTheActionGroupAndSaves() {
        let page = createAutomationView({
            "autoMarkEnabled": true
        });
        let report = findChild(page.view, "autoMarkReportSetting");
        let scopeFirstCount = findChild(page.view, "autoMarkScopeFirstCountSetting");
        verify(readingIndex(page.view, report) > readingIndex(page.view, scopeFirstCount), "the report switch comes after the last action option");
        compare(report.value, true);
        compare(findChild(findChild(page.view, "autoMarkActionGroup"), "autoMarkReportSetting"), report, "the report switch belongs to the Action group");
        report.value = false;
        compare(page.host.stored.autoMarkReportEnabled, false);
        page.view.destroy();
        page.host.destroy();
    }

    // The Operator sits between the two conditions and between the two scope options, as the user reads them.
    function test_operatorsSitBetweenTheirOptions() {
        let page = createAutomationView({
            "autoMarkEnabled": true
        });
        let triggerAge = findChild(page.view, "autoMarkTriggerAgeSetting");
        let triggerAgeDays = findChild(page.view, "autoMarkTriggerAgeDaysSetting");
        let triggerOperator = findChild(page.view, "autoMarkTriggerMatchSetting");
        let triggerCount = findChild(page.view, "autoMarkTriggerCountSetting");
        verify(readingIndex(page.view, triggerAge) < readingIndex(page.view, triggerOperator), "the old messages condition comes before the Operator");
        verify(readingIndex(page.view, triggerAgeDays) < readingIndex(page.view, triggerOperator), "the older-than slider comes before the Operator");
        verify(readingIndex(page.view, triggerOperator) < readingIndex(page.view, triggerCount), "the Operator comes before the many messages condition");
        let scopeAge = findChild(page.view, "autoMarkScopeAgeSetting");
        let scopeOperator = findChild(page.view, "autoMarkScopeMatchSetting");
        let scopeFirst = findChild(page.view, "autoMarkScopeFirstSetting");
        verify(readingIndex(page.view, scopeAge) < readingIndex(page.view, scopeOperator), "the old messages option comes before the scope Operator");
        verify(readingIndex(page.view, scopeOperator) < readingIndex(page.view, scopeFirst), "the scope Operator comes before the after-the-first option");
        compare(findChild(page.view, "autoMarkScopeMatchSetting").label, "Operator");
        compare(findChild(page.view, "autoMarkTriggerMatchSetting").label, "Operator");
        page.view.destroy();
        page.host.destroy();
    }

    // Conditions and Action are shown as titled cards inside the open group, and the operator choices read Or and And.
    function test_subgroupsAreTitledCardsAndOperatorsReadOrAndAnd() {
        let page = createAutomationView({
            "autoMarkEnabled": true
        });
        let conditions = findChild(page.view, "autoMarkConditionsGroup");
        let action = findChild(page.view, "autoMarkActionGroup");
        compare(conditions.title, "Conditions");
        compare(action.title, "Action");
        verify(conditions.radius > 0, "a group must have rounded corners to read as a card");
        verify(action.radius > 0, "a group must have rounded corners to read as a card");
        let options = findChild(page.view, "autoMarkTriggerMatchSetting").options;
        compare(options[0].label, "Or");
        compare(options[1].label, "And");
        let scopeOptions = findChild(page.view, "autoMarkScopeMatchSetting").options;
        compare(scopeOptions[0].label, "Or");
        compare(scopeOptions[1].label, "And");
        page.view.destroy();
        page.host.destroy();
    }

    // The sliders of the conditions and of the scope have no heading, because the switch above each one already names it.
    function test_sliderHeadingsAreHiddenBecauseTheSwitchesDescribeThem() {
        let page = createAutomationView({
            "autoMarkEnabled": true
        });
        let sliderNames = ["autoMarkTriggerAgeDaysSetting", "autoMarkTriggerCountAboveSetting", "autoMarkScopeAgeDaysSetting", "autoMarkScopeFirstCountSetting"];
        for (let index = 0; index < sliderNames.length; index++) {
            let heading = findChild(findChild(page.view, sliderNames[index]), "settingsSliderLabel");
            verify(heading, sliderNames[index] + " must have a heading object");
            compare(heading.visible, false, sliderNames[index] + " has no visible heading");
        }
        page.view.destroy();
        page.host.destroy();
    }

    // Each switch sits in a card together with the slider it controls, so the two read as one option.
    function test_eachSwitchSitsInItsCardWithItsSlider() {
        let page = createAutomationView({
            "autoMarkEnabled": true
        });
        let triggerAgeCard = findChild(page.view, "autoMarkTriggerAgeCard");
        verify(findChild(triggerAgeCard, "autoMarkTriggerAgeSetting"), "the old messages switch is in its card");
        verify(findChild(triggerAgeCard, "autoMarkTriggerAgeDaysSetting"), "the older-than slider is in the old messages card");
        let triggerCountCard = findChild(page.view, "autoMarkTriggerCountCard");
        verify(findChild(triggerCountCard, "autoMarkTriggerCountSetting"), "the many messages switch is in its card");
        verify(findChild(triggerCountCard, "autoMarkTriggerCountAboveSetting"), "the more-than slider is in the many messages card");
        let scopeAgeCard = findChild(page.view, "autoMarkScopeAgeCard");
        verify(findChild(scopeAgeCard, "autoMarkScopeAgeSetting"), "the old messages scope switch is in its card");
        verify(findChild(scopeAgeCard, "autoMarkScopeAgeDaysSetting"), "the scope older-than slider is in its card");
        let scopeFirstCard = findChild(page.view, "autoMarkScopeFirstCard");
        verify(findChild(scopeFirstCard, "autoMarkScopeFirstSetting"), "the after-the-first switch is in its card");
        verify(findChild(scopeFirstCard, "autoMarkScopeFirstCountSetting"), "the after-the-first slider is in its card");
        page.view.destroy();
        page.host.destroy();
    }

    // Turning off one condition while the other is on is allowed, but turning off the last one turns the other back on.
    function test_turningOffTheLastConditionTurnsThePartnerBackOn() {
        let page = createAutomationView({
            "autoMarkEnabled": true,
            "autoMarkTriggerAgeEnabled": true,
            "autoMarkTriggerCountEnabled": true
        });
        let triggerAge = findChild(page.view, "autoMarkTriggerAgeSetting");
        let triggerCount = findChild(page.view, "autoMarkTriggerCountSetting");
        triggerAge.value = false;
        compare(triggerCount.value, true, "the other condition stays on while one is still on");
        triggerCount.value = false;
        compare(triggerAge.value, true, "the old messages condition turns back on");
        compare(triggerCount.value, false);
        compare(page.host.stored.autoMarkTriggerAgeEnabled, true);
        compare(findChild(page.view, "autoMarkProblemText"), null, "no explanation is needed once a condition is on");
        page.view.destroy();
        page.host.destroy();
    }

    // Turning off one scope option while the other is on is allowed, but turning off the last one turns the other back on.
    function test_turningOffTheLastScopeOptionTurnsThePartnerBackOn() {
        let page = createAutomationView({
            "autoMarkEnabled": true,
            "autoMarkScopeAgeEnabled": true,
            "autoMarkScopeFirstEnabled": true
        });
        let scopeAge = findChild(page.view, "autoMarkScopeAgeSetting");
        let scopeFirst = findChild(page.view, "autoMarkScopeFirstSetting");
        scopeFirst.value = false;
        compare(scopeAge.value, true, "the other scope option stays on while one is still on");
        scopeAge.value = false;
        compare(scopeFirst.value, true, "the after-the-first option turns back on");
        compare(scopeAge.value, false);
        compare(page.host.stored.autoMarkScopeFirstEnabled, true);
        compare(findChild(page.view, "autoMarkProblemText"), null, "no explanation is needed once a message option is on");
        page.view.destroy();
        page.host.destroy();
    }

    name: "SettingsAutomationView"

    // A host page that stores plugin values, as the settings page does for the controls inside it.
    Component {
        id: hostComponent

        Item {
            property var stored: ({
            })

            // Save one value under its key, as the host does for every setting control.
            function saveValue(key, value) {
                let next = Object.assign({
                }, stored);
                next[key] = value;
                stored = next;
            }

            // Load a saved value, or the fallback when nothing is saved under the key.
            function loadValue(key, fallback) {
                return stored[key] !== undefined ? stored[key] : fallback;
            }

        }

    }

}
