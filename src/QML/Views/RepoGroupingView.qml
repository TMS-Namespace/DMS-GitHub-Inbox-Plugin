// RepoGroupingView.qml - renders repository-based inbox groups.

pragma ComponentBehavior: Bound

import QtQuick
import "../../JS/Helpers/GroupLoading.js" as GroupLoading
import ".."
import qs.Common

Column {
    id: view

    property var authorsByThread: ({})
    property var groupingModel: null
    property var groups: []
    // Deferring applies to the first build only; later updates stay synchronous to keep the scroll position.
    property bool initialBuildDone: false
    property bool isBusy: false
    property bool showAuthorInfo: true
    property int titleLines: GitHubConstants.defaultTitleLines

    signal closePopout
    signal markRepoDone(var items)
    signal markRepoRead(var items)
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
            isExpanded: function (group) {
                return view.isGroupExpanded(group.repository);
            }
            width: view.width

            sourceComponent: Component {
                RepoGroupingGroupView {
                    authorsByThread: view.authorsByThread
                    expanded: view.isGroupExpanded(groupLoader.modelData.repository)
                    groupData: groupLoader.modelData
                    isBusy: view.isBusy
                    showAuthorInfo: view.showAuthorInfo
                    titleLines: view.titleLines
                    width: groupLoader.width

                    onClosePopout: view.closePopout()
                    onMarkRepoDone: function (items) {
                        view.markRepoDone(items);
                    }
                    onMarkRepoRead: function (items) {
                        view.markRepoRead(items);
                    }
                    onMarkThreadDone: function (threadId) {
                        view.markThreadDone(threadId);
                    }
                    onMarkThreadRead: function (threadId) {
                        view.markThreadRead(threadId);
                    }
                    onMarkThreadReadAfterOpen: function (threadId) {
                        view.markThreadReadAfterOpen(threadId);
                    }
                    onMarkThreadUnread: function (threadId) {
                        view.markThreadUnread(threadId);
                    }
                    onRequestThreadAuthors: function (threadId, subjectApiUrl, subjectType) {
                        view.requestThreadAuthors(threadId, subjectApiUrl, subjectType);
                    }
                    onToggleExpanded: view.toggleGroup(groupLoader.modelData.repository)
                }
            }

            // Cards load in no particular order, so look at all of them once the current batch exists.
            onLoaded: Qt.callLater(view.finishInitialBuild)
        }
    }
}
