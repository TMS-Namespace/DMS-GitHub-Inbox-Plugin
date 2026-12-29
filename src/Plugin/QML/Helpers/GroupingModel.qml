// GroupingModel.qml - shared state of the popup's grouping modes: filters, expansion and persistence.
// Derived models decide how messages become groups by overriding buildGroups().
import ".."
import "../../JS/Contracts/Inbox/FilterChoice.js" as FilterChoice
import "../../JS/Helpers/Inbox/GroupingRules.js" as GroupingRules
import QtQuick

QtObject {
    id: model

    property var expandedGroups: ({
    })
    property var expandedGroupsState: ({
        [PluginConstants.expandedStateDefaultKey]: true
    })
    readonly property var filteredMessages: GroupingRules.visibleMessages(messages, readFilter, participationFilter)
    property int groupItemLimit: PluginConstants.defaultGroupItemLimit
    readonly property var groups: buildGroups(filteredMessages)
    readonly property bool hasDisplayedMessages: filteredMessages.length > 0
    property var messages: []
    property string participationFilter: FilterChoice.Both // yes | no | both
    property string readFilter: FilterChoice.Both // yes | no | both

    signal persistExpandedGroups(var state)

    // Publish a new expansion state and hand it to the owner for persistence.
    function applyExpandedState(nextState) {
        expandedGroups = nextState;
        persistExpandedGroups(nextState);
    }

    // Derived models return their groups; this base has none.
    function buildGroups(items) {
        return [];
    }

    // Persist one coherent collapsed state for all current groups.
    function collapseAllGroups() {
        applyExpandedState(GroupingRules.collapseAllState(PluginConstants.expandedStateDefaultKey));
    }

    // Apply the default expansion policy only where no explicit choice exists.
    function defaultExpandedGroups() {
        return GroupingRules.isDefaultExpanded(expandedGroups, PluginConstants.expandedStateDefaultKey);
    }

    // Persist one coherent expanded state for all current groups.
    function expandAllGroups() {
        applyExpandedState(GroupingRules.expandAllState(PluginConstants.expandedStateDefaultKey));
    }

    // Honor an explicit group choice before falling back to the default.
    function isGroupExpanded(groupKey) {
        return GroupingRules.isGroupExpanded(expandedGroups, groupKey, PluginConstants.expandedStateDefaultKey);
    }

    // Replace expansion state so bindings and persistence observe the user's choice.
    function toggleGroup(groupKey) {
        applyExpandedState(GroupingRules.toggledExpandedState(expandedGroups, groupKey, PluginConstants.expandedStateDefaultKey));
    }

    Component.onCompleted: {
        expandedGroups = GroupingRules.normalizeExpandedState(expandedGroupsState, PluginConstants.expandedStateDefaultKey);
    }
    onExpandedGroupsStateChanged: {
        expandedGroups = GroupingRules.normalizeExpandedState(expandedGroupsState, PluginConstants.expandedStateDefaultKey);
    }
}
