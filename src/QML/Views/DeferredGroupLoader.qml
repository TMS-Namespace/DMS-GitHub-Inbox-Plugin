// DeferredGroupLoader.qml - builds one group card, deferring cards below the first screen.
//
// The host builds popup content synchronously, so every card built up front delays the popup.

import QtQuick
import "../../JS/Helpers/GroupLoading.js" as GroupLoading
import ".."

Loader {
    property var groups: []
    required property int index
    property bool initialBuildDone: false
    property var isExpanded: null
    required property var modelData

    asynchronous: !initialBuildDone && !GroupLoading.isOnFirstScreen(groups, index, GitHubConstants.popupFirstScreenRowCount, isExpanded)
}
