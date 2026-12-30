// InboxPreferencesService.qml - normalized, plugin-backed widget preferences.
pragma ComponentBehavior: Bound

import "../.."
import "../../../JS/Contracts/Automation/AutoMarkAction.js" as AutoMarkAction
import "../../../JS/Contracts/Automation/AutoMarkOperator.js" as AutoMarkOperator
import "../../../JS/Contracts/Inbox/FilterChoice.js" as FilterChoice
import "../../../JS/Contracts/Inbox/GroupingMode.js" as GroupingMode
import "../../../JS/Helpers/Inbox/AutoMarkRules.js" as AutoMarkRules
import "../../../JS/Helpers/Inbox/InboxRules.js" as InboxRules
import QtQuick

Item {
    id: preferences

    property string autoMarkAction: normalizeAutoMarkAction(pluginData.autoMarkAction)
    property bool autoMarkEnabled: InboxRules.pluginDataBool(pluginData.autoMarkEnabled, PluginConstants.defaultAutoMarkEnabled)
    // Whether the report of the messages that auto-marking took is shown as a notification.
    property bool autoMarkReportEnabled: InboxRules.pluginDataBool(pluginData.autoMarkReportEnabled, PluginConstants.defaultAutoMarkReportEnabled)
    // The policy the auto-marking rules read, built from every auto-marking setting at once.
    readonly property var autoMarkPolicy: AutoMarkRules.createPolicy({
        "enabled": autoMarkEnabled,
        "triggerAgeEnabled": autoMarkTriggerAgeEnabled,
        "triggerAgeDays": autoMarkTriggerAgeDays,
        "triggerCountEnabled": autoMarkTriggerCountEnabled,
        "triggerCountAbove": autoMarkTriggerCountAbove,
        "triggerMatch": autoMarkTriggerMatch,
        "scopeAgeEnabled": autoMarkScopeAgeEnabled,
        "scopeAgeDays": autoMarkScopeAgeDays,
        "scopeFirstEnabled": autoMarkScopeFirstEnabled,
        "scopeFirstCount": autoMarkScopeFirstCount,
        "scopeMatch": autoMarkScopeMatch,
        "action": autoMarkAction
    })
    // The reasons the policy is inconsistent; while any applies, no message is marked.
    readonly property var autoMarkProblems: AutoMarkRules.validatePolicy(autoMarkPolicy)
    property bool autoMarkScopeFirstEnabled: InboxRules.pluginDataBool(pluginData.autoMarkScopeFirstEnabled, PluginConstants.defaultAutoMarkScopeFirstEnabled)
    property int autoMarkScopeFirstCount: boundedInteger(pluginData.autoMarkScopeFirstCount, PluginConstants.defaultAutoMarkScopeFirstCount, PluginConstants.minAutoMarkScopeFirstCount, PluginConstants.maxAutoMarkScopeFirstCount)
    property string autoMarkScopeMatch: normalizeOperator(pluginData.autoMarkScopeMatch)
    property bool autoMarkScopeAgeEnabled: InboxRules.pluginDataBool(pluginData.autoMarkScopeAgeEnabled, PluginConstants.defaultAutoMarkScopeAgeEnabled)
    property int autoMarkScopeAgeDays: boundedInteger(pluginData.autoMarkScopeAgeDays, PluginConstants.defaultAutoMarkScopeAgeDays, PluginConstants.minAutoMarkScopeAgeDays, PluginConstants.maxAutoMarkScopeAgeDays)
    property int autoMarkTriggerAgeDays: boundedInteger(pluginData.autoMarkTriggerAgeDays, PluginConstants.defaultAutoMarkTriggerAgeDays, PluginConstants.minAutoMarkTriggerAgeDays, PluginConstants.maxAutoMarkTriggerAgeDays)
    property bool autoMarkTriggerAgeEnabled: InboxRules.pluginDataBool(pluginData.autoMarkTriggerAgeEnabled, PluginConstants.defaultAutoMarkTriggerAgeEnabled)
    property int autoMarkTriggerCountAbove: boundedInteger(pluginData.autoMarkTriggerCountAbove, PluginConstants.defaultAutoMarkTriggerCountAbove, PluginConstants.minAutoMarkTriggerCountAbove, PluginConstants.maxAutoMarkTriggerCountAbove)
    property bool autoMarkTriggerCountEnabled: InboxRules.pluginDataBool(pluginData.autoMarkTriggerCountEnabled, PluginConstants.defaultAutoMarkTriggerCountEnabled)
    property string autoMarkTriggerMatch: normalizeOperator(pluginData.autoMarkTriggerMatch)
    property string clearCacheRequestFlag: pluginData.clearCacheRequested || ""
    property bool enableNotifications: InboxRules.pluginDataBool(pluginData.enableNotifications, PluginConstants.defaultEnableNotifications)
    property int fetchPageLimit: boundedInteger(pluginData.fetchPageLimit, ProvidersManager.activeProperties.defaultPageLimit, PluginConstants.minFetchPageLimit, ProvidersManager.activeProperties.maximumPageLimit)
    property int groupItemLimit: boundedInteger(pluginData.groupItemLimit, PluginConstants.defaultGroupItemLimit, PluginConstants.minGroupItemLimit, PluginConstants.maxGroupItemLimit)
    property string groupingMode: normalizeGroupingMode(pluginData.groupingMode || GroupingMode.ByRepository)
    property bool loadAuthorInfo: InboxRules.pluginDataBool(pluginData.loadAuthorInfo, true)
    property string participationFilter: normalizeTriStateFilter(pluginData.participationFilter || FilterChoice.Both)
    property var pluginData: ({
    })
    property var pluginService: null
    property int pollIntervalMs: InboxRules.pollIntervalMs(pluginData.pollInterval, ProvidersManager.activeProperties.defaultPollIntervalSeconds, ProvidersManager.activeProperties.minPollIntervalSeconds)
    property real popoutHeight: {
        let groups = Math.max(PluginConstants.minPopupHeightUnits, popupHeightUnits);
        let perGroup = PluginConstants.popoutGroupHeaderHeightPx + Math.max(1, titleLines) * PluginConstants.popoutTitleLineHeightContributionPx;
        let estimated = groups * perGroup + PluginConstants.popoutHeightBasePaddingPx;
        return Math.max(PluginConstants.popoutMinHeightPx, Math.min(PluginConstants.popoutMaxHeightPx, estimated));
    }
    property int popupHeightUnits: {
        let value = pluginData.popupHeight;
        if (value === undefined || value === "")
            value = pluginData.popupItems || PluginConstants.defaultPopupHeightUnits;

        return boundedInteger(value, PluginConstants.defaultPopupHeightUnits, PluginConstants.minPopupHeightUnits, PluginConstants.maxPopupHeightUnits);
    }
    property string readFilter: normalizeTriStateFilter(pluginData.readFilter || FilterChoice.Both)
    property int titleLines: boundedInteger(pluginData.titleLines, PluginConstants.defaultTitleLines, PluginConstants.minTitleLines, PluginConstants.maxTitleLines)

    // Clamp persisted numeric preferences before they reach layout or request configuration.
    function boundedInteger(value, fallback, minimum, maximum) {
        let parsed = parseInt(value);
        if (isNaN(parsed))
            return fallback;

        return Math.max(minimum, Math.min(maximum, parsed));
    }

    // Fall back to the done action, the default, rather than retaining an unknown saved action.
    function normalizeAutoMarkAction(value) {
        let normalized = String(value || "");
        return AutoMarkAction.isValid(normalized) ? normalized : AutoMarkAction.Done;
    }

    // Fall back to the or operator, the default combination, rather than retaining an unknown saved choice.
    function normalizeOperator(value) {
        let normalized = String(value || "");
        return AutoMarkOperator.isValid(normalized) ? normalized : AutoMarkOperator.Or;
    }

    // Fall back to a supported mode rather than retaining an unknown saved value.
    function normalizeGroupingMode(value) {
        return String(value || "") === GroupingMode.ByDate ? GroupingMode.ByDate : GroupingMode.ByRepository;
    }

    // Keep persisted filter state within the supported yes/no/both domain.
    function normalizeTriStateFilter(value) {
        let normalized = String(value || "").toLowerCase();
        return normalized === FilterChoice.Yes || normalized === FilterChoice.No ? normalized : FilterChoice.Both;
    }

    // Delegate a preference write to the host only after its service is attached.
    function persist(key, value) {
        if (pluginService)
            pluginService.savePluginData(PluginConstants.pluginNamespaceId, key, value);

    }

    // Persist a changed mode without writing again for an unchanged selection.
    function setGroupingMode(value) {
        let nextValue = normalizeGroupingMode(value);
        if (groupingMode === nextValue)
            return ;

        groupingMode = nextValue;
        persist("groupingMode", nextValue);
    }

    // Persist only a normalized participation selection.
    function setParticipationFilter(value) {
        let nextValue = normalizeTriStateFilter(value);
        if (participationFilter === nextValue)
            return ;

        participationFilter = nextValue;
        persist("participationFilter", nextValue);
    }

    // Persist only a normalized read selection.
    function setReadFilter(value) {
        let nextValue = normalizeTriStateFilter(value);
        if (readFilter === nextValue)
            return ;

        readFilter = nextValue;
        persist("readFilter", nextValue);
    }

}
