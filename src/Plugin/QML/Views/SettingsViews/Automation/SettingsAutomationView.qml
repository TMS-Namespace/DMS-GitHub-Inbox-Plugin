// SettingsAutomationView.qml - the Automation group, which holds the auto-marking rules that mark inbox messages after each refresh.
pragma ComponentBehavior: Bound

import "../../.."
import "../../../../JS/Contracts/Automation/AutoMarkAction.js" as AutoMarkAction
import "../../../../JS/Contracts/Automation/AutoMarkOperator.js" as AutoMarkOperator
import "../../../../JS/Contracts/Automation/AutoMarkProblem.js" as AutoMarkProblem
import "../../../../JS/Helpers/Inbox/AutoMarkRules.js" as AutoMarkRules
import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.DCommon.Widgets
import qs.Modules.Plugins

Column {
    id: automationView

    // Unit words shown after the numbers of the sliders.
    readonly property string dayUnit: "day"
    readonly property string messageUnit: "message"
    // The policy the current control values describe; the rules are the same ones the widget applies.
    readonly property var currentPolicy: AutoMarkRules.createPolicy({
        "enabled": autoMarkSection.value,
        "triggerAgeEnabled": triggerAgeSetting.value,
        "triggerAgeDays": triggerAgeDaysSetting.value,
        "triggerCountEnabled": triggerCountSetting.value,
        "triggerCountAbove": triggerCountAboveSetting.value,
        "triggerMatch": triggerMatchSetting.value,
        "scopeAgeEnabled": scopeAgeSetting.value,
        "scopeAgeDays": scopeAgeDaysSetting.value,
        "scopeFirstEnabled": scopeFirstSetting.value,
        "scopeFirstCount": scopeFirstCountSetting.value,
        "scopeMatch": scopeMatchSetting.value,
        "action": actionSetting.value
    })
    // The sentences that explain why the current choices cannot run; empty when they are consistent or auto-marking is off.
    readonly property var problemLabels: AutoMarkRules.validatePolicy(currentPolicy).map((problem) => {
        return AutoMarkProblem.label(problem);
    })

    // Load the saved value of every control in the view, as the host page does once it has attached its settings.
    function loadValue() {
        loadControls(automationSection);
    }

    // Load each control under a container, at any depth, that can load its own saved value.
    function loadControls(container) {
        for (let child of container.children) {
            if (child.loadValue)
                child.loadValue();

            loadControls(child);
        }
    }

    // The operator choices, shown in the same order by both groups.
    function operatorOptions() {
        return [{
            "label": AutoMarkOperator.label(AutoMarkOperator.Or),
            "value": AutoMarkOperator.Or
        }, {
            "label": AutoMarkOperator.label(AutoMarkOperator.And),
            "value": AutoMarkOperator.And
        }];
    }

    // Keep one of a pair of options on: when the user turns one off while the other is already off, the other turns on by itself.
    // A toggle that has not loaded its saved value yet is ignored, so opening the page never changes a saved choice.
    function keepOneOn(changed, other) {
        if (changed.isInitialized && !changed.value && !other.value)
            other.value = true;

    }

    spacing: Theme.spacingM
    width: parent.width

    SettingsSection {
        id: automationSection

        description: "Mark inbox messages automatically after each refresh to reduce noise"
        iconName: "auto_mode"
        sectionName: "automationSettingsSection"
        title: "Automation"

        SettingsToggleSection {
            id: autoMarkSection

            defaultValue: PluginConstants.defaultAutoMarkEnabled
            description: "Mark the messages that match the conditions below, and perform the defined below action action."
            objectName: "autoMarkEnabledSetting"
            settingKey: "autoMarkEnabled"
            title: "Auto-Marking"

            SettingsSubgroup {
                objectName: "autoMarkConditionsGroup"
                title: "Conditions"

                SettingsOptionCard {
                    objectName: "autoMarkTriggerAgeCard"

                    ToggleSetting {
                        id: triggerAgeSetting

                        defaultValue: PluginConstants.defaultAutoMarkTriggerAgeEnabled
                        description: "Trigger for repositories with messages older than below number of days"
                        enabled: autoMarkSection.value
                        label: "Age trigger"
                        objectName: "autoMarkTriggerAgeSetting"
                        settingKey: "autoMarkTriggerAgeEnabled"
                        onValueChanged: automationView.keepOneOn(triggerAgeSetting, triggerCountSetting)
                    }

                    SettingsSlider {
                        id: triggerAgeDaysSetting

                        defaultValue: PluginConstants.defaultAutoMarkTriggerAgeDays
                        enabled: autoMarkSection.value && triggerAgeSetting.value
                        label: ""
                        maximum: PluginConstants.maxAutoMarkTriggerAgeDays
                        minimum: PluginConstants.minAutoMarkTriggerAgeDays
                        objectName: "autoMarkTriggerAgeDaysSetting"
                        settingKey: "autoMarkTriggerAgeDays"
                        unit: automationView.dayUnit
                    }

                }

                SelectionSetting {
                    id: triggerMatchSetting

                    defaultValue: AutoMarkOperator.Or
                    description: "Set the operator for combining conditions"
                    enabled: autoMarkSection.value
                    label: "Operator"
                    objectName: "autoMarkTriggerMatchSetting"
                    options: automationView.operatorOptions()
                    settingKey: "autoMarkTriggerMatch"
                }

                SettingsOptionCard {
                    objectName: "autoMarkTriggerCountCard"

                    ToggleSetting {
                        id: triggerCountSetting

                        defaultValue: PluginConstants.defaultAutoMarkTriggerCountEnabled
                        description: "A repository with more messages than the number below"
                        enabled: autoMarkSection.value
                        label: "Count trigger"
                        objectName: "autoMarkTriggerCountSetting"
                        settingKey: "autoMarkTriggerCountEnabled"
                        onValueChanged: automationView.keepOneOn(triggerCountSetting, triggerAgeSetting)
                    }

                    SettingsSlider {
                        id: triggerCountAboveSetting

                        defaultValue: PluginConstants.defaultAutoMarkTriggerCountAbove
                        enabled: autoMarkSection.value && triggerCountSetting.value
                        label: ""
                        maximum: PluginConstants.maxAutoMarkTriggerCountAbove
                        minimum: PluginConstants.minAutoMarkTriggerCountAbove
                        objectName: "autoMarkTriggerCountAboveSetting"
                        settingKey: "autoMarkTriggerCountAbove"
                        unit: automationView.messageUnit
                    }

                }

            }

            SettingsSubgroup {
                objectName: "autoMarkActionGroup"
                title: "Action"

                SelectionSetting {
                    id: actionSetting

                    defaultValue: AutoMarkAction.Done
                    description: "The action to perform on messages that match the trigger conditions, either mark as read or mark as done"
                    enabled: autoMarkSection.value
                    label: "Action"
                    objectName: "autoMarkActionSetting"
                    options: [{
                        "label": AutoMarkAction.label(AutoMarkAction.Read),
                        "value": AutoMarkAction.Read
                    }, {
                        "label": AutoMarkAction.label(AutoMarkAction.Done),
                        "value": AutoMarkAction.Done
                    }]
                    settingKey: "autoMarkAction"
                }

                SettingsOptionCard {
                    objectName: "autoMarkScopeAgeCard"

                    ToggleSetting {
                        id: scopeAgeSetting

                        defaultValue: PluginConstants.defaultAutoMarkScopeAgeEnabled
                        description: "Marks each message of a triggered repository older than the below number of days."
                        enabled: autoMarkSection.value
                        label: "Act on age filter"
                        objectName: "autoMarkScopeAgeSetting"
                        settingKey: "autoMarkScopeAgeEnabled"
                        onValueChanged: automationView.keepOneOn(scopeAgeSetting, scopeFirstSetting)
                    }

                    SettingsSlider {
                        id: scopeAgeDaysSetting

                        defaultValue: PluginConstants.defaultAutoMarkScopeAgeDays
                        enabled: autoMarkSection.value && scopeAgeSetting.value
                        label: ""
                        maximum: PluginConstants.maxAutoMarkScopeAgeDays
                        minimum: PluginConstants.minAutoMarkScopeAgeDays
                        objectName: "autoMarkScopeAgeDaysSetting"
                        settingKey: "autoMarkScopeAgeDays"
                        unit: automationView.dayUnit
                    }

                }

                SelectionSetting {
                    id: scopeMatchSetting

                    defaultValue: AutoMarkOperator.Or
                    description: "Set how multiple filters are combined."
                    enabled: autoMarkSection.value
                    label: "Operator"
                    objectName: "autoMarkScopeMatchSetting"
                    options: automationView.operatorOptions()
                    settingKey: "autoMarkScopeMatch"
                }

                SettingsOptionCard {
                    objectName: "autoMarkScopeFirstCard"

                    ToggleSetting {
                        id: scopeFirstSetting

                        defaultValue: PluginConstants.defaultAutoMarkScopeFirstEnabled
                        description: "Marks each message of a triggered repository that comes after the below number of newest messages."
                        enabled: autoMarkSection.value
                        label: "Act on count filter"
                        objectName: "autoMarkScopeFirstSetting"
                        settingKey: "autoMarkScopeFirstEnabled"
                        onValueChanged: automationView.keepOneOn(scopeFirstSetting, scopeAgeSetting)
                    }

                    SettingsSlider {
                        id: scopeFirstCountSetting

                        defaultValue: PluginConstants.defaultAutoMarkScopeFirstCount
                        enabled: autoMarkSection.value && scopeFirstSetting.value
                        label: ""
                        maximum: PluginConstants.maxAutoMarkScopeFirstCount
                        minimum: PluginConstants.minAutoMarkScopeFirstCount
                        objectName: "autoMarkScopeFirstCountSetting"
                        settingKey: "autoMarkScopeFirstCount"
                        unit: automationView.messageUnit
                    }

                }

                ToggleSetting {
                    id: reportSetting

                    defaultValue: PluginConstants.defaultAutoMarkReportEnabled
                    description: "Show a notification after each run with the a report of count of messages it marked, per repository."
                    enabled: autoMarkSection.value
                    label: "Notify of what is marked"
                    objectName: "autoMarkReportSetting"
                    settingKey: "autoMarkReportEnabled"
                }

            }

            // The explanations of an inconsistent choice; the list is empty while the choices are consistent or auto-marking is off.
            Column {
                spacing: Theme.spacingS
                width: parent.width

                Repeater {
                    model: automationView.problemLabels

                    StyledText {
                        required property string modelData

                        color: Theme.error
                        font.pixelSize: Theme.fontSizeSmall
                        objectName: "autoMarkProblemText"
                        text: modelData
                        width: parent.width
                        wrapMode: Text.WordWrap
                    }

                }

            }

        }

    }

}
