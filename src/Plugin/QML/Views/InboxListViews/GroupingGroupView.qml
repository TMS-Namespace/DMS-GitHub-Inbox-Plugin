// GroupingGroupView.qml - expandable message group, either for one repository or for one date bucket.
pragma ComponentBehavior: Bound

import "../.."
import "../../../JS/Helpers/Inbox/InboxRules.js" as InboxRules
import QtQuick
import qs.Common
import qs.DCommon.Widgets

Rectangle {
    id: groupCard

    // Rotation of the group chevron while the group is collapsed, in degrees; expanded it points down.
    readonly property int collapsedChevronRotationDegrees: -90
    property var authorsByThread: ({
    })
    property bool expanded: false
    property var groupData: ({
    })
    readonly property bool hasActionItems: actionItems().length > 0
    readonly property bool hasUnreadActionItems: visibleUnreadCount() > 0
    property bool headerActionsHovered: headerArea.containsMouse || readArea.hovered || doneArea.hovered
    property bool isBusy: false
    property bool showAuthorInfo: true
    // Repository groups show the repository avatar in the header; date groups show the bucket label alone.
    property bool showRepositoryHeader: false
    property int titleLines: PluginConstants.defaultTitleLines

    signal closePopout()
    signal markGroupDone(var items)
    signal markGroupRead(var items)
    signal markThreadDone(string threadId)
    signal markThreadRead(string threadId)
    signal markThreadReadAfterOpen(string threadId)
    signal markThreadUnread(string threadId)
    signal requestThreadAuthors(string threadId, string subjectApiUrl, string subjectType)
    signal toggleExpanded()

    // Use the full group membership for bulk actions rather than only its visible rows.
    function actionItems() {
        return groupData.items || [];
    }

    // Keep counts consistent with complete group membership.
    function countItems() {
        return groupData.allItems || groupData.items || [];
    }

    // Count actionable unread items for the group's read control.
    function visibleUnreadCount() {
        return InboxRules.countUnreadItems(actionItems());
    }

    border.color: Theme.outlineMedium
    border.width: 1
    color: Theme.nestedSurface
    implicitHeight: groupColumn.implicitHeight + Theme.spacingS * 2
    radius: Theme.cornerRadius

    Column {
        id: groupColumn

        anchors.left: parent.left
        anchors.leftMargin: Theme.spacingS + PluginConstants.popoutGroupContentHorizontalInsetDelta
        anchors.margins: Theme.spacingS
        anchors.right: parent.right
        anchors.rightMargin: Theme.spacingS + PluginConstants.popoutGroupContentHorizontalInsetDelta
        anchors.top: parent.top

        Item {
            id: groupHeader

            height: Theme.fontSizeMedium + PluginConstants.popoutRepoHeaderHeightDelta
            width: parent.width

            MouseArea {
                id: headerArea

                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                hoverEnabled: true
                onClicked: groupCard.toggleExpanded()
            }

            Row {
                anchors.left: parent.left
                anchors.leftMargin: Theme.spacingXS + PluginConstants.popoutGroupHeaderLeadingInsetDelta
                anchors.right: groupMeta.left
                anchors.rightMargin: Theme.spacingS
                anchors.verticalCenter: parent.verticalCenter
                spacing: Theme.spacingXS

                Item {
                    id: repositoryAvatar

                    anchors.verticalCenter: parent.verticalCenter
                    height: Math.min(Theme.fontSizeMedium + PluginConstants.messageAuthorRowHeightDelta, groupHeader.height)
                    objectName: "repositoryGroupAvatar"
                    visible: groupCard.showRepositoryHeader
                    width: groupCard.showRepositoryHeader ? height : 0

                    RoundedAvatar {
                        anchors.fill: parent
                        fallbackIcon: "folder"
                        fallbackIconSize: PluginConstants.popoutRepoAvatarFallbackIconSizePx
                        source: groupCard.groupData.repoAvatarUrl || ""
                    }

                }

                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    color: Theme.surfaceText
                    elide: Text.ElideRight
                    font.pixelSize: Theme.fontSizeSmall
                    font.weight: Font.Medium
                    text: groupCard.groupData.label || ""
                    width: Math.max(0, parent.width - (groupCard.showRepositoryHeader ? repositoryAvatar.width + parent.spacing : 0))
                }

            }

            Row {
                id: groupMeta

                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: Theme.spacingXS

                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    // Sets the buttons a little further from the count badge than from each other.
                    rightPadding: Theme.spacingXS
                    spacing: Theme.spacingXS

                    SpinningActionButton {
                        id: readArea

                        anchors.verticalCenter: parent.verticalCenter
                        backgroundColor: Theme.withAlpha(Theme.surfaceContainer, PluginConstants.actionButtonBackgroundOpacity)
                        buttonSize: PluginConstants.popoutRepoDoneButtonSizePx
                        enabled: !groupCard.isBusy && groupCard.hasUnreadActionItems
                        iconColor: readArea.hovered ? Theme.primary : Theme.surfaceText
                        iconSize: PluginConstants.popoutRepoDoneIconSizePx
                        objectName: "groupReadButton"
                        opacity: groupCard.hasUnreadActionItems && groupCard.headerActionsHovered ? 1 : 0
                        symbol: "mark_email_read"
                        tooltipText: groupCard.isBusy ? "Not available during refresh" : "Mark group as read"
                        visible: groupCard.expanded && groupCard.hasActionItems
                        onClicked: groupCard.markGroupRead(groupCard.actionItems())
                    }

                    SpinningActionButton {
                        id: doneArea

                        anchors.verticalCenter: parent.verticalCenter
                        backgroundColor: Theme.withAlpha(Theme.surfaceContainer, PluginConstants.actionButtonBackgroundOpacity)
                        buttonSize: PluginConstants.popoutRepoDoneButtonSizePx
                        enabled: !groupCard.isBusy
                        iconColor: doneArea.hovered ? Theme.primary : Theme.surfaceText
                        iconSize: PluginConstants.popoutRepoDoneIconSizePx
                        objectName: "groupDoneButton"
                        opacity: groupCard.headerActionsHovered ? 1 : 0
                        symbol: "done"
                        tooltipText: groupCard.isBusy ? "Not available during refresh" : "Mark group as done"
                        visible: groupCard.expanded && groupCard.hasActionItems
                        onClicked: groupCard.markGroupDone(groupCard.actionItems())
                    }

                }

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    color: (groupCard.groupData.unreadCount || 0) > 0 ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, PluginConstants.popoutRepoCountBadgeUnreadOpacity) : Qt.rgba(Theme.surfaceVariant.r, Theme.surfaceVariant.g, Theme.surfaceVariant.b, PluginConstants.popoutRepoCountBadgeReadOpacity)
                    height: Theme.fontSizeSmall + PluginConstants.popoutRepoCountBadgeHeightDelta
                    objectName: "groupCountBadge"
                    radius: Math.max(0, Math.min(height / 2, Theme.cornerRadius + PluginConstants.popoutRepoCountBadgeRadiusDelta))
                    visible: groupCard.hasActionItems
                    width: groupCountText.implicitWidth + Theme.spacingS

                    StyledText {
                        id: groupCountText

                        anchors.centerIn: parent
                        color: (groupCard.groupData.unreadCount || 0) > 0 ? Theme.primary : Theme.surfaceVariantText
                        font.pixelSize: Theme.fontSizeSmall + PluginConstants.popoutRepoCountFontSizeDelta
                        font.weight: Font.Medium
                        text: {
                            let items = groupCard.countItems();
                            let unread = groupCard.groupData.unreadCount || 0;
                            return unread < items.length ? (unread + "/" + items.length) : String(items.length);
                        }
                    }

                }

                DIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    color: Theme.surfaceVariantText
                    name: "expand_more"
                    rotation: groupCard.expanded ? 0 : groupCard.collapsedChevronRotationDegrees
                    size: PluginConstants.popoutRepoExpandIconSizePx

                    Behavior on rotation {
                        NumberAnimation {
                            duration: PluginConstants.popoutRepoExpandRotationDurationMs
                        }

                    }

                }

            }

        }

        CollapsibleGroupBody {
            id: groupItems

            expanded: groupCard.expanded
            objectName: "groupBody"
            width: parent.width

            Repeater {
                model: groupItems.contentNeeded ? groupCard.groupData.items || [] : []

                delegate: InboxMessageRow {
                    id: messageDelegate

                    required property var modelData

                    allowAuthorRequests: false
                    authors: groupCard.showAuthorInfo ? (groupCard.authorsByThread[messageDelegate.modelData.threadId] || []) : []
                    extraHeight: groupCard.showRepositoryHeader ? PluginConstants.repositoryGroupMessageExtraHeightPx : 0
                    isBusy: groupCard.isBusy
                    messageData: messageDelegate.modelData
                    objectName: "groupMessageRow"
                    showAuthors: groupCard.showAuthorInfo
                    showRepositoryInfo: !groupCard.showRepositoryHeader
                    titleLines: groupCard.titleLines
                    width: groupItems.width
                    onClosePopout: groupCard.closePopout()
                    onMarkDone: function(threadId) {
                        groupCard.markThreadDone(threadId);
                    }
                    onMarkRead: function(threadId) {
                        groupCard.markThreadRead(threadId);
                    }
                    onMarkReadAfterOpen: function(threadId) {
                        groupCard.markThreadReadAfterOpen(threadId);
                    }
                    onMarkUnread: function(threadId) {
                        groupCard.markThreadUnread(threadId);
                    }
                    onRequestAuthors: function(threadId, subjectApiUrl, subjectType) {
                        groupCard.requestThreadAuthors(threadId, subjectApiUrl, subjectType);
                    }
                }

            }

        }

    }

}
