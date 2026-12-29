// InboxMessageRow.qml - Single GitHub inbox message row for popout list
pragma ComponentBehavior: Bound

import "../.."
import "../../../JS/Helpers/Display/CalendarTime.js" as CalendarTime
import "../../../JS/Helpers/Display/MessageRowRules.js" as MessageRowRules
import QtQuick
import qs.Common
import qs.DCommon.Widgets

Item {
    id: row

    // Minimum row height in medium font lines, so the row keeps room for its text.
    readonly property int minimumRowHeightFontLines: 3
    // Stacking level of the hover action buttons, placing them above the row content.
    readonly property int actionButtonsStackLevel: 10
    // Opacity of the border tint on unread rows in this view.
    readonly property real unreadBorderOpacity: 0.3
    property bool allowAuthorRequests: true
    // Keep the existing card-height budget independent of the fitted avatar dimensions.
    property int authorColumnHeight: showAuthors ? ProvidersManager.activeProperties.maximumDisplayedAuthors * (Theme.fontSizeMedium + PluginConstants.messageAuthorRowHeightDelta) : 0
    property bool authorRequestSent: false
    readonly property int authorRowHeight: Math.max(0, Math.min(Theme.fontSizeMedium + PluginConstants.messageAuthorRowHeightDelta, Math.floor((height - 2 * Theme.spacingS - (ProvidersManager.activeProperties.maximumDisplayedAuthors - 1) * minimumAuthorRowSpacing) / ProvidersManager.activeProperties.maximumDisplayedAuthors)))
    // Distribute three stable author slots across the height reserved for the configured title lines.
    readonly property real authorRowSpacing: Math.max(minimumAuthorRowSpacing, Math.floor((height - 2 * Theme.spacingS - ProvidersManager.activeProperties.maximumDisplayedAuthors * authorRowHeight) / (ProvidersManager.activeProperties.maximumDisplayedAuthors - 1)))
    property var authors: []
    readonly property int avatarSize: authorRowHeight
    property int contentMinHeight: showRepositoryInfo ? dateContentHeight : Theme.fontSizeMedium * 2 + PluginConstants.messageRowContentMinHeightDelta + (Math.max(1, titleLines) * (Theme.fontSizeMedium + PluginConstants.messageRowTitleLineHeightDelta)) + mainInfoSpacing
    // Date cards reserve configured title lines, not the current title's wrapped length.
    readonly property int dateContentHeight: Math.ceil(titleFontMetrics.height) * Math.max(1, titleLines) + repositoryRowHeight + Math.ceil(metadataFontMetrics.height) + 2 * mainInfoSpacing + 2 * Theme.spacingS
    property int extraHeight: 0
    property bool isBusy: false
    property var limitedAuthors: {
        let list = resolvedAuthors || [];
        if (list.length <= ProvidersManager.activeProperties.maximumDisplayedAuthors)
            return list;

        return list.slice(0, ProvidersManager.activeProperties.maximumDisplayedAuthors);
    }
    readonly property real mainInfoSpacing: Theme.spacingXS + PluginConstants.messageMainInfoColumnSpacingDelta
    property var messageData: ({
    })
    // Use only the minimum gap in the height budget to avoid a sizing feedback loop.
    readonly property real minimumAuthorRowSpacing: Math.max(0, (Theme.spacingXXS || 0) + PluginConstants.messageAuthorColumnItemSpacingDelta)
    property var openExternalUrlHandler: function(url) {
        Qt.openUrlExternally(url);
    }
    readonly property var providerApi: ProvidersManager.activeApi
    property string reason: providerApi ? providerApi.reasonLabel(messageData.reason) : "Activity"
    // The validated repository address, shared by the repository link, its tooltip and the repository avatar fallback.
    readonly property string repositoryWebUrl: MessageRowRules.repositoryWebUrl(messageData, providerApi)
    property int repositoryRowHeight: showRepositoryInfo ? Theme.fontSizeMedium + PluginConstants.messageAuthorRowHeightDelta : 0
    property int repositoryRowSpacing: showRepositoryInfo ? mainInfoSpacing : 0
    property var resolvedAuthors: authors || []
    property int rowHeight: Math.max(contentMinHeight, authorColumnHeight + (showRepositoryInfo ? (ProvidersManager.activeProperties.maximumDisplayedAuthors - 1) * minimumAuthorRowSpacing + 2 * Theme.spacingS : Theme.spacingM + PluginConstants.messageRowAuthorColumnPaddingDelta))
    property bool showAuthors: true
    property bool showRepositoryInfo: false
    property string subjectApiUrl: messageData.subjectApiUrl || ""
    property string subjectDisplay: MessageRowRules.joinSubjectLabel(subjectLabel, subjectReference)
    property string subjectIcon: providerApi ? providerApi.subjectIconName(subjectType) : "notifications"
    property string subjectLabel: providerApi ? providerApi.subjectDisplayLabel(subjectType) : subjectType
    property string subjectReference: providerApi ? providerApi.subjectReferenceLabel(subjectType, subjectApiUrl, webUrl, messageData.subjectReference || "") : ""
    property string subjectType: messageData.subjectType || "Message"
    property string threadId: messageData.threadId || ""
    property string title: messageData.title || "(untitled)"
    property int titleLines: PluginConstants.defaultTitleLines
    property bool unread: messageData.unread || false
    property string updatedAt: messageData.updatedAt || ""
    property string updatedText: providerApi ? CalendarTime.relativeTimeFromIso(updatedAt) : ""
    property string webUrl: MessageRowRules.subjectWebUrl(messageData, providerApi)

    signal closePopout()
    signal markDone(string threadId)
    signal markRead(string threadId)
    signal markReadAfterOpen(string threadId)
    signal markUnread(string threadId)
    signal requestAuthors(string threadId, string subjectApiUrl, string subjectType)

    // Close the popup before opening a validated author destination.
    function openAuthorProfile(url) {
        if (MessageRowRules.isOpenableWebUrl(url, providerApi)) {
            row.closePopout();
            row.openExternalUrlHandler(url);
        }
    }

    // Close first, open the destination, then request optimistic read synchronization.
    function openMessageUrl() {
        if (!MessageRowRules.isOpenableWebUrl(webUrl, providerApi))
            return ;

        let shouldMarkRead = MessageRowRules.shouldMarkReadAfterOpen(row.unread, row.threadId);
        row.closePopout();
        row.openExternalUrlHandler(webUrl);
        if (shouldMarkRead)
            row.markReadAfterOpen(row.threadId);

    }

    // Close the popup before opening the validated repository destination.
    function openRepository() {
        if (!MessageRowRules.isOpenableWebUrl(repositoryWebUrl, providerApi))
            return ;

        row.closePopout();
        row.openExternalUrlHandler(repositoryWebUrl);
    }

    // Report to the owner that this row is visible and still lacks authors; the owner's service schedules the staggered fetch.
    // The flag keeps the report to one per thread, until the thread or its update time changes.
    function requestAuthorsIfNeeded() {
        let needed = MessageRowRules.needsAuthorRequest({
            "allowed": allowAuthorRequests,
            "showAuthors": showAuthors,
            "alreadySent": authorRequestSent,
            "threadId": threadId,
            "authorCount": resolvedAuthors.length
        });
        if (!needed)
            return ;

        authorRequestSent = true;
        requestAuthors(threadId, subjectApiUrl, subjectType);
    }

    height: Math.max(Theme.fontSizeMedium * row.minimumRowHeightFontLines + PluginConstants.messageRowMinHeightDelta, rowHeight) + extraHeight
    Component.onCompleted: requestAuthorsIfNeeded()
    onAllowAuthorRequestsChanged: requestAuthorsIfNeeded()
    onResolvedAuthorsChanged: {
        if (resolvedAuthors.length > 0)
            authorRequestSent = true;

        requestAuthorsIfNeeded();
    }
    onShowAuthorsChanged: requestAuthorsIfNeeded()
    onThreadIdChanged: {
        authorRequestSent = false;
        requestAuthorsIfNeeded();
    }
    onUpdatedAtChanged: {
        authorRequestSent = false;
        requestAuthorsIfNeeded();
    }

    FontMetrics {
        id: titleFontMetrics

        font: titleText.font
    }

    FontMetrics {
        id: metadataFontMetrics

        font: subjectTypeLabel.font
    }

    Rectangle {
        anchors.fill: parent
        border.color: row.unread ? Theme.withAlpha(Theme.primary, row.unreadBorderOpacity) : Theme.outlineMedium
        border.width: row.unread ? 1 : PluginConstants.messageRowBorderWidthPx
        color: row.unread ? Theme.withAlpha(Theme.primary, PluginConstants.messageRowUnreadBackgroundOpacity) : Theme.nestedSurface
        radius: Theme.cornerRadius
    }

    MouseArea {
        id: rowArea

        acceptedButtons: Qt.NoButton
        anchors.fill: parent
        hoverEnabled: true
    }

    Row {
        anchors.fill: parent
        anchors.margins: Theme.spacingS
        spacing: Theme.spacingS

        Item {
            id: iconSlot

            height: parent.height
            width: PluginConstants.messageIconSlotWidthPx

            Rectangle {
                anchors.top: parent.top
                color: Qt.rgba(Theme.surfaceVariant.r, Theme.surfaceVariant.g, Theme.surfaceVariant.b, PluginConstants.messageIconBadgeBackgroundOpacity)
                height: PluginConstants.messageIconBadgeHeightPx
                radius: Math.max(0, Math.min(PluginConstants.messageIconBadgeWidthPx / 2, Theme.cornerRadius + PluginConstants.messageIconBadgeRadiusDelta))
                width: PluginConstants.messageIconBadgeWidthPx

                DIcon {
                    anchors.centerIn: parent
                    color: row.unread ? Theme.primary : Theme.surfaceVariantText
                    name: row.subjectIcon
                    size: PluginConstants.messageSubjectIconSizePx
                }

            }

        }

        Item {
            id: bodySlot

            height: parent.height
            width: parent.width - iconSlot.width - Theme.spacingS

            Row {
                anchors.fill: parent
                spacing: Theme.spacingS

                Column {
                    id: mainInfo

                    anchors.top: parent.top
                    spacing: row.mainInfoSpacing
                    width: (row.showAuthors && row.limitedAuthors.length > 0) ? Math.max(PluginConstants.messageMainInfoMinWidthPx, Math.floor(bodySlot.width * PluginConstants.messageMainInfoWidthRatio)) : bodySlot.width

                    Item {
                        id: titleHost

                        height: Math.max(titleText.paintedHeight, titleText.implicitHeight)
                        width: parent.width

                        StyledText {
                            id: titleText

                            color: Theme.surfaceText
                            elide: Text.ElideRight
                            font.pixelSize: Theme.fontSizeSmall
                            font.weight: row.unread ? Font.DemiBold : Font.Medium
                            maximumLineCount: Math.max(1, row.titleLines)
                            objectName: "messageTitleText"
                            text: row.title
                            width: parent.width
                            wrapMode: Text.Wrap
                        }

                        MouseArea {
                            id: titleLink

                            cursorShape: row.webUrl ? Qt.PointingHandCursor : Qt.ArrowCursor
                            height: titleHost.height
                            hoverEnabled: true
                            objectName: "messageTitleLink"
                            width: Math.min(titleText.paintedWidth, titleText.width)
                            onClicked: row.openMessageUrl()
                        }

                        LeftAlignedTooltip {
                            hoverArea: titleLink
                            multiline: true
                            objectName: "messageTitleTooltip"
                            target: titleText
                            text: MessageRowRules.linkTooltipText(titleText.truncated ? row.title : "", PluginConstants.openWebPageTooltipText, row.webUrl, row.providerApi)
                        }

                    }

                    Item {
                        id: repositoryInfoRow

                        height: row.showRepositoryInfo ? Theme.fontSizeMedium + PluginConstants.messageAuthorRowHeightDelta : 0
                        visible: row.showRepositoryInfo
                        width: parent.width

                        Item {
                            id: repositoryAvatar

                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            height: row.avatarSize
                            objectName: "repositoryAvatar"
                            width: row.avatarSize

                            RoundedAvatar {
                                anchors.fill: parent
                                fallbackIcon: "folder"
                                fallbackIconSize: PluginConstants.popoutRepoAvatarFallbackIconSizePx
                                source: MessageRowRules.repositoryAvatarUrl(row.messageData, row.providerApi)
                            }

                        }

                        StyledText {
                            id: repositoryName

                            anchors.left: repositoryAvatar.right
                            anchors.leftMargin: Theme.spacingXS
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            color: Theme.withAlpha(Theme.surfaceVariantText, PluginConstants.messageSecondaryTextOpacity)
                            elide: Text.ElideRight
                            font.pixelSize: Theme.fontSizeSmall
                            font.weight: Font.Medium
                            maximumLineCount: 1
                            objectName: "repositoryNameText"
                            text: row.messageData.repository || PluginConstants.unknownRepositoryLabel
                            wrapMode: Text.NoWrap
                        }

                        MouseArea {
                            id: repositoryLink

                            anchors.fill: parent
                            cursorShape: row.repositoryWebUrl ? Qt.PointingHandCursor : Qt.ArrowCursor
                            hoverEnabled: true
                            objectName: "repositoryLink"
                            onClicked: row.openRepository()
                        }

                        LeftAlignedTooltip {
                            hoverArea: repositoryLink
                            multiline: true
                            objectName: "repositoryTooltip"
                            target: repositoryName
                            text: MessageRowRules.linkTooltipText(repositoryName.truncated ? repositoryName.text : "", PluginConstants.openRepoWebPageTooltipText, row.repositoryWebUrl, row.providerApi)
                        }

                    }

                    Row {
                        objectName: "messageMetadataRow"
                        spacing: Theme.spacingXS
                        width: parent.width

                        StyledText {
                            id: subjectTypeLabel

                            color: Theme.withAlpha(Theme.surfaceVariantText, PluginConstants.messageMetadataTextOpacity)
                            font.pixelSize: Theme.fontSizeSmall + PluginConstants.messageMetadataFontSizeDelta
                            text: row.subjectDisplay
                        }

                        StyledText {
                            color: Theme.withAlpha(Theme.surfaceVariantText, PluginConstants.messageMetadataTextOpacity)
                            font.pixelSize: Theme.fontSizeSmall + PluginConstants.messageMetadataFontSizeDelta
                            text: "\u2022"
                        }

                        StyledText {
                            color: Theme.withAlpha(Theme.surfaceVariantText, PluginConstants.messageMetadataTextOpacity)
                            font.pixelSize: Theme.fontSizeSmall + PluginConstants.messageMetadataFontSizeDelta
                            text: row.reason
                        }

                        StyledText {
                            color: Theme.withAlpha(Theme.surfaceVariantText, PluginConstants.messageMetadataTextOpacity)
                            font.pixelSize: Theme.fontSizeSmall + PluginConstants.messageMetadataFontSizeDelta
                            text: "\u2022"
                        }

                        StyledText {
                            color: Theme.withAlpha(Theme.surfaceVariantText, PluginConstants.messageMetadataTextOpacity)
                            elide: Text.ElideRight
                            font.pixelSize: Theme.fontSizeSmall + PluginConstants.messageMetadataFontSizeDelta
                            text: row.updatedText
                        }

                    }

                }

                Item {
                    id: authorInfo

                    height: parent.height
                    visible: row.showAuthors && row.limitedAuthors.length > 0
                    width: Math.max(PluginConstants.messageAuthorColumnMinWidthPx, bodySlot.width - mainInfo.width - Theme.spacingS)

                    Column {
                        id: authorColumn

                        anchors.right: parent.right
                        anchors.top: parent.top
                        spacing: row.authorRowSpacing

                        Repeater {
                            model: row.limitedAuthors

                            delegate: Item {
                                id: authorDelegate

                                required property var modelData

                                height: row.authorRowHeight
                                width: authorInfo.width

                                Row {
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: Theme.spacingXS

                                    Item {
                                        id: avatarHost

                                        height: row.avatarSize
                                        width: row.avatarSize

                                        RoundedAvatar {
                                            anchors.fill: parent
                                            fallbackIcon: "person"
                                            fallbackIconSize: PluginConstants.authorAvatarFallbackIconSizePx
                                            objectName: "authorAvatar"
                                            source: MessageRowRules.authorAvatarUrl(authorDelegate.modelData, row.providerApi)
                                        }

                                    }

                                    StyledText {
                                        id: authorName

                                        anchors.verticalCenter: parent.verticalCenter
                                        color: Theme.withAlpha(Theme.surfaceVariantText, PluginConstants.messageSecondaryTextOpacity)
                                        elide: Text.ElideRight
                                        font.pixelSize: Theme.fontSizeSmall + PluginConstants.authorNameFontSizeDelta
                                        maximumLineCount: 1
                                        objectName: "authorNameText"
                                        text: MessageRowRules.authorDisplayName(authorDelegate.modelData)
                                        width: Math.max(PluginConstants.authorNameMinWidthPx, authorInfo.width - avatarHost.width - Theme.spacingXS)
                                        wrapMode: Text.NoWrap
                                    }

                                }

                                MouseArea {
                                    id: authorLink

                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    hoverEnabled: true
                                    objectName: "authorProfileLink"
                                    onClicked: row.openAuthorProfile(MessageRowRules.authorProfileUrl(authorDelegate.modelData, row.providerApi))
                                }

                                LeftAlignedTooltip {
                                    hoverArea: authorLink
                                    multiline: true
                                    objectName: "authorTooltip"
                                    target: authorName
                                    text: MessageRowRules.linkTooltipText(authorName.truncated ? authorName.text : "", PluginConstants.openAuthorWebPageTooltipText, MessageRowRules.authorProfileUrl(authorDelegate.modelData, row.providerApi), row.providerApi)
                                }

                            }

                        }

                    }

                }

            }

        }

    }

    // -- Hover actions --------------------------------------------------------
    Item {
        id: actionsHost

        anchors.bottom: parent.bottom
        anchors.bottomMargin: Theme.spacingXS + PluginConstants.messageActionsHostMarginDelta
        anchors.left: parent.left
        anchors.leftMargin: Theme.spacingXS + PluginConstants.messageActionsHostMarginDelta
        height: PluginConstants.messageActionsHostHeightPx
        width: PluginConstants.messageActionsHostWidthPx
        z: row.actionButtonsStackLevel

        MouseArea {
            id: actionsHoverArea

            acceptedButtons: Qt.NoButton
            anchors.fill: parent
            hoverEnabled: true
        }

        Row {
            id: actionButtons

            opacity: visible ? 1 : 0
            spacing: Theme.spacingXS + PluginConstants.messageActionButtonsSpacingDelta
            visible: rowArea.containsMouse || actionsHoverArea.containsMouse || readToggleArea.hovered || doneArea.hovered

            SpinningActionButton {
                id: readToggleArea

                backgroundColor: Theme.withAlpha(Theme.surfaceContainer, PluginConstants.actionButtonBackgroundOpacity)
                buttonSize: PluginConstants.messageActionButtonSizePx
                enabled: !row.isBusy && row.threadId !== ""
                iconColor: readToggleArea.hovered ? Theme.primary : Theme.surfaceText
                iconSize: PluginConstants.messageActionButtonIconSizePx
                objectName: "messageReadButton"
                symbol: row.unread ? "mark_email_read" : "mark_email_unread"
                tooltipText: row.unread ? "Mark as read" : "Mark as unread"
                onClicked: {
                    if (row.unread)
                        row.markRead(row.threadId);
                    else
                        row.markUnread(row.threadId);
                }
            }

            SpinningActionButton {
                id: doneArea

                backgroundColor: Theme.withAlpha(Theme.surfaceContainer, PluginConstants.actionButtonBackgroundOpacity)
                buttonSize: PluginConstants.messageActionButtonSizePx
                enabled: !row.isBusy && row.threadId !== ""
                iconColor: doneArea.hovered ? Theme.primary : Theme.surfaceText
                iconSize: PluginConstants.messageActionButtonIconSizePx
                objectName: "messageDoneButton"
                symbol: "done"
                tooltipText: "Mark as done"
                onClicked: row.markDone(row.threadId)
            }

            Behavior on opacity {
                NumberAnimation {
                    duration: PluginConstants.messageActionsFadeDurationMs
                }

            }

        }

    }

}
