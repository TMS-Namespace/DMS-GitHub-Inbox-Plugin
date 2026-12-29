// GroupingView.qml - renders inbox groups, either by repository or by date bucket.
pragma ComponentBehavior: Bound

import "../.."
import "../../../JS/Helpers/Inbox/GroupLoading.js" as GroupLoading
import QtQuick
import qs.Common

Column {
    id: view

    property var authorsByThread: ({
    })
    property var groupingModel: null
    property var groups: []
    // Deferring applies to the first build only; later updates stay synchronous to keep the scroll position.
    property bool initialBuildDone: false
    property bool isBusy: false
    property bool showAuthorInfo: true
    // Repository groups show the repository avatar in each header; date groups show their label.
    property bool showRepositoryHeaders: false
    property int titleLines: PluginConstants.defaultTitleLines

    signal closePopout()
    signal markGroupDone(var items)
    signal markGroupRead(var items)
    signal markThreadDone(string threadId)
    signal markThreadRead(string threadId)
    signal markThreadReadAfterOpen(string threadId)
    signal markThreadUnread(string threadId)
    signal requestThreadAuthors(string threadId, string subjectApiUrl, string subjectType)

    // Stop deferring once no card is left to load; a card turned synchronous would block until built.
    function finishInitialBuild() {
        if (GroupLoading.isEveryGroupLoaded(cards))
            initialBuildDone = true;

    }

    // Honor an explicit group choice before falling back to the default.
    function isGroupExpanded(groupKey) {
        return groupingModel ? groupingModel.isGroupExpanded(groupKey) : true;
    }

    // Replace expansion state so bindings and persistence observe the user's choice.
    function toggleGroup(groupKey) {
        if (groupingModel)
            groupingModel.toggleGroup(groupKey);

    }

    spacing: Theme.spacingS

    Repeater {
        id: cards

        model: view.groups

        delegate: DeferredGroupLoader {
            id: groupLoader

            groups: view.groups
            initialBuildDone: view.initialBuildDone
            isExpanded: function(group) {
                return view.isGroupExpanded(group.key);
            }
            width: view.width
            // Cards load in no particular order, so look at all of them once the current batch exists.
            onLoaded: Qt.callLater(view.finishInitialBuild)

            sourceComponent: Component {
                GroupingGroupView {
                    authorsByThread: view.authorsByThread
                    expanded: view.isGroupExpanded(groupLoader.modelData.key)
                    groupData: groupLoader.modelData
                    isBusy: view.isBusy
                    showAuthorInfo: view.showAuthorInfo
                    showRepositoryHeader: view.showRepositoryHeaders
                    titleLines: view.titleLines
                    width: groupLoader.width
                    onClosePopout: view.closePopout()
                    onMarkGroupDone: function(items) {
                        view.markGroupDone(items);
                    }
                    onMarkGroupRead: function(items) {
                        view.markGroupRead(items);
                    }
                    onMarkThreadDone: function(threadId) {
                        view.markThreadDone(threadId);
                    }
                    onMarkThreadRead: function(threadId) {
                        view.markThreadRead(threadId);
                    }
                    onMarkThreadReadAfterOpen: function(threadId) {
                        view.markThreadReadAfterOpen(threadId);
                    }
                    onMarkThreadUnread: function(threadId) {
                        view.markThreadUnread(threadId);
                    }
                    onRequestThreadAuthors: function(threadId, subjectApiUrl, subjectType) {
                        view.requestThreadAuthors(threadId, subjectApiUrl, subjectType);
                    }
                    onToggleExpanded: view.toggleGroup(groupLoader.modelData.key)
                }

            }

        }

    }

}
