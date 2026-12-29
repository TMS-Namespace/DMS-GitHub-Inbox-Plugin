// PopoutPanel.qml - Popup content for the inbox messages list.
//
// Pure visual component.  Filtering, grouping and expanded-state
// management lives in the grouping models.
pragma ComponentBehavior: Bound

import "../.."
import "../../../JS/Contracts/Inbox/FilterChoice.js" as FilterChoice
import "../../../JS/Contracts/Inbox/GroupingMode.js" as GroupingMode
import "../../../JS/Helpers/Display/CalendarTime.js" as CalendarTime
import QtQuick
import qs.Common
import qs.DCommon.Widgets

Item {
    // =========================================================================
    //  HEADER HOVER BUTTONS
    // =========================================================================
    // =========================================================================
    //  GROUPED INBOX MESSAGE LIST
    // =========================================================================
    // =========================================================================
    //  STATES
    // =========================================================================

    id: panel

    // Modulus that keeps the last two digits of the year in the update label.
    readonly property int twoDigitYearModulus: 100
    // Offset from Theme.fontSizeSmall for the last-updated label.
    readonly property int lastUpdatedFontSizeDelta: -4
    // Smallest font size in pixels that the last-updated label may use.
    readonly property int lastUpdatedMinimumFontPixelSize: 6
    // Opacity of the last-updated label, which stays subdued beside the header.
    readonly property real lastUpdatedOpacity: 0.4
    // Stacking level of the last-updated label and the header buttons, above the message list.
    readonly property int headerOverlayStackLevel: 101
    // Stacking level of the invisible header hover area, just below the header overlay.
    readonly property int headerHoverStackLevel: 100
    // Stacking level of the filter bar, above the grouped message list.
    readonly property int filterBarStackLevel: 5
    // Icon size of the prompt shown when no token is configured.
    readonly property int tokenPromptIconSizePx: 46
    // Icon size of the blocking-error placeholder.
    readonly property int errorStateIconSizePx: 42
    // Icon size of the placeholder shown while messages load.
    readonly property int loadingStateIconSizePx: 42
    // Icon size of the placeholder shown when there are no messages.
    readonly property int emptyStateIconSizePx: 48
    property bool _headerHovered: headerHoverArea.containsMouse || expandAllArea.hovered || collapseAllArea.hovered || refreshAllArea.hovered || markAllArea.hovered || closeArea.hovered || settingsArea.hovered
    property real _relativeTimeReferenceMs: Date.now()
    property bool anyBusy: isRefreshBusy
    property var authorsByThread: ({
    })
    property string errorMessage: ""
    property var expandedDateGroupsState: ({
        [PluginConstants.expandedStateDefaultKey]: true
    })
    property var expandedReposState: ({
        [PluginConstants.expandedStateDefaultKey]: true
    })
    property int groupItemLimit: PluginConstants.defaultGroupItemLimit
    property string groupingMode: GroupingMode.ByRepository // repo | date
    property bool hasBlockingError: hasError && messages.length === 0 && !isLoading
    property bool hasDisplayedMessages: groupingMode === GroupingMode.ByDate ? dateGrouping.hasDisplayedMessages : repoGrouping.hasDisplayedMessages
    property bool hasError: errorMessage !== ""
    property real headerHoverBottomInset: 0
    property real headerHoverHeight: headerOffset
    property real headerOffset: 0
    property bool isAuthorFetching: false
    property bool isDownloadingAvatars: false
    property bool isLoading: false
    property bool isOperating: false
    property bool isRefreshBusy: isLoading || isAuthorFetching || isDownloadingAvatars || isOperating
    property real lastUpdated: 0
    // -- Inputs ---------------------------------------------------------------
    property var messages: []
    property string participationFilter: FilterChoice.Both // yes | no | both
    property bool popupOpen: false
    property string readFilter: FilterChoice.Both // yes | no | both
    property string refreshTooltipText: {
        if (panel.anyBusy)
            return "Refresh in progress";

        if (panel.hasError)
            return panel.errorMessage || "Last refresh failed";

        return "Refresh " + ProvidersManager.activeProperties.displayName + " inbox";
    }
    property bool showAuthorInfo: true
    property int titleLines: PluginConstants.defaultTitleLines
    property bool tokenConfigured: false
    property int unreadCount: 0

    signal closePopout()
    signal markAllRead()
    signal markDateGroupDone(var items)
    signal markDateGroupRead(var items)
    signal markRepoDone(var items)
    signal markRepoRead(var items)
    signal markThreadDone(string threadId)
    signal markThreadRead(string threadId)
    signal markThreadReadAfterOpen(string threadId)
    signal markThreadUnread(string threadId)
    signal openSettings()
    signal participationFilterChangedByUser(string value)
    signal persistExpandedDateGroups(var state)
    signal persistExpandedRepos(var state)
    signal readFilterChangedByUser(string value)
    // -- Actions --------------------------------------------------------------
    signal refreshNow()
    signal requestThreadAuthors(string threadId, string subjectApiUrl, string subjectType)

    // Format the user-facing update label without changing its stored UTC timestamp.
    function _lastUpdatedText() {
        let timestamp = Number(lastUpdated || 0);
        if (timestamp <= 0)
            return "";

        // The clock and date are local, as the view shows them to the user; the elapsed split is calculated in CalendarTime.
        let updated = new Date(timestamp);
        let elapsed = CalendarTime.elapsedHoursAndMinutes(timestamp, _relativeTimeReferenceMs);
        return "Updated " + _padTwo(updated.getHours()) + ":" + _padTwo(updated.getMinutes()) + " " + _padTwo(updated.getDate()) + "/" + _padTwo(updated.getMonth() + 1) + "/" + _padTwo(updated.getFullYear() % panel.twoDigitYearModulus) + " (" + _padTwo(elapsed.hours) + ":" + _padTwo(elapsed.minutes) + " min. ago)";
    }

    // Keep timestamp label fields at a stable width.
    function _padTwo(value) {
        let text = String(Math.max(0, Math.floor(value)));
        return text.length < 2 ? "0" + text : text;
    }

    // Route group controls to the model selected by the current grouping mode.
    function activeGroupingModel() {
        return groupingMode === GroupingMode.ByDate ? dateGrouping : repoGrouping;
    }

    onLastUpdatedChanged: _relativeTimeReferenceMs = Date.now()
    onPopupOpenChanged: {
        if (popupOpen)
            _relativeTimeReferenceMs = Date.now();

    }

    // -- Models ---------------------------------------------------------------
    RepoGroupingModel {
        id: repoGrouping

        expandedGroupsState: panel.expandedReposState
        groupItemLimit: panel.groupItemLimit
        messages: panel.messages
        participationFilter: panel.participationFilter
        readFilter: panel.readFilter
        onPersistExpandedGroups: function(state) {
            panel.persistExpandedRepos(state);
        }
    }

    DateGroupingModel {
        id: dateGrouping

        expandedGroupsState: panel.expandedDateGroupsState
        groupItemLimit: panel.groupItemLimit
        messages: panel.messages
        participationFilter: panel.participationFilter
        readFilter: panel.readFilter
        onPersistExpandedGroups: function(state) {
            panel.persistExpandedDateGroups(state);
        }
    }

    StyledText {
        id: lastUpdatedLabel

        anchors.right: parent.right
        anchors.rightMargin: Theme.spacingS
        color: Theme.surfaceVariantText
        font.pixelSize: Math.max(panel.lastUpdatedMinimumFontPixelSize, Theme.fontSizeSmall + panel.lastUpdatedFontSizeDelta)
        opacity: panel.lastUpdatedOpacity
        text: panel._lastUpdatedText()
        visible: panel.lastUpdated > 0 && !headerButtons.visible
        y: -panel.headerOffset + (panel.headerHoverHeight - height) / 2
        z: panel.headerOverlayStackLevel
    }

    MouseArea {
        id: headerHoverArea

        acceptedButtons: Qt.NoButton
        height: panel.headerHoverHeight
        hoverEnabled: true
        width: parent.width
        x: 0
        y: -panel.headerHoverBottomInset - panel.headerHoverHeight
        z: panel.headerHoverStackLevel
    }

    Row {
        id: headerButtons

        anchors.right: parent.right
        anchors.rightMargin: Theme.spacingXS
        opacity: visible ? 1 : 0
        spacing: Theme.spacingS + PluginConstants.popoutHeaderButtonSpacingDelta
        visible: panel.anyBusy || panel.hasError || panel._headerHovered
        y: -panel.headerOffset + Theme.spacingXS
        z: panel.headerOverlayStackLevel

        SpinningActionButton {
            id: expandAllArea

            backgroundColor: Theme.withAlpha(Theme.surfaceContainer, PluginConstants.actionButtonBackgroundOpacity)
            buttonSize: PluginConstants.popoutHeaderButtonSizePx
            color: backgroundColor
            enabled: panel.tokenConfigured
            iconColor: expandAllArea.hovered ? Theme.primary : Theme.surfaceText
            iconSize: PluginConstants.popoutHeaderButtonIconSizePx
            keepColorWhenDisabled: true
            objectName: "expandAllButton"
            symbol: "unfold_more"
            tooltipText: "Expand all groups"
            visible: panel._headerHovered
            onClicked: panel.activeGroupingModel().expandAllGroups()
        }

        SpinningActionButton {
            id: collapseAllArea

            backgroundColor: Theme.withAlpha(Theme.surfaceContainer, PluginConstants.actionButtonBackgroundOpacity)
            buttonSize: PluginConstants.popoutHeaderButtonSizePx
            color: backgroundColor
            enabled: panel.tokenConfigured
            iconColor: collapseAllArea.hovered ? Theme.primary : Theme.surfaceText
            iconSize: PluginConstants.popoutHeaderButtonIconSizePx
            keepColorWhenDisabled: true
            objectName: "collapseAllButton"
            symbol: "unfold_less"
            tooltipText: "Collapse all groups"
            visible: panel._headerHovered
            onClicked: panel.activeGroupingModel().collapseAllGroups()
        }

        SpinningActionButton {
            id: refreshAllArea

            backgroundColor: Theme.withAlpha(Theme.surfaceContainer, PluginConstants.actionButtonBackgroundOpacity)
            buttonSize: PluginConstants.popoutHeaderButtonSizePx
            color: backgroundColor
            enabled: !panel.anyBusy && panel.tokenConfigured
            iconColor: panel.hasError ? Theme.error : Theme.surfaceText
            iconSize: PluginConstants.popoutHeaderButtonIconSizePx
            keepColorWhenDisabled: true
            objectName: "refreshInboxButton"
            symbol: "refresh"
            symbolVisible: !panel.anyBusy
            onClicked: panel.refreshNow()

            DSpinner {
                anchors.centerIn: parent
                color: Theme.primary
                running: panel.popupOpen && panel.anyBusy
                size: PluginConstants.popoutHeaderButtonIconSizePx
                visible: panel.anyBusy
            }

            MouseArea {
                id: refreshTooltipHover

                acceptedButtons: Qt.NoButton
                anchors.fill: parent
                hoverEnabled: true
            }

            LeftAlignedTooltip {
                hoverArea: refreshTooltipHover
                multiline: true
                objectName: "refreshErrorTooltip"
                target: refreshAllArea
                text: panel.refreshTooltipText
            }

            Rectangle {
                anchors.right: parent.right
                anchors.top: parent.top
                color: Theme.error
                height: width
                radius: width / 2
                visible: panel.hasError && !panel.anyBusy
                width: Theme.fontSizeSmall

                StyledText {
                    anchors.centerIn: parent
                    color: Theme.surfaceText
                    font.pixelSize: Theme.fontSizeSmall + PluginConstants.popoutErrorBadgeFontSizeDelta
                    text: "!"
                }

            }

        }

        SpinningActionButton {
            id: markAllArea

            backgroundColor: Theme.withAlpha(Theme.surfaceContainer, PluginConstants.actionButtonBackgroundOpacity)
            buttonSize: PluginConstants.popoutHeaderButtonSizePx
            color: backgroundColor
            enabled: !panel.anyBusy
            iconColor: markAllArea.hovered ? Theme.primary : Theme.surfaceText
            iconSize: PluginConstants.popoutHeaderButtonIconSizePx
            keepColorWhenDisabled: true
            objectName: "markAllReadButton"
            symbol: "done_all"
            tooltipText: "Mark all as read"
            visible: panel._headerHovered && panel.tokenConfigured && panel.unreadCount > 0
            onClicked: panel.markAllRead()
        }

        SpinningActionButton {
            id: settingsArea

            backgroundColor: Theme.withAlpha(Theme.surfaceContainer, PluginConstants.actionButtonBackgroundOpacity)
            buttonSize: PluginConstants.popoutHeaderButtonSizePx
            color: backgroundColor
            iconColor: settingsArea.hovered ? Theme.primary : Theme.surfaceText
            iconSize: PluginConstants.popoutHeaderButtonIconSizePx
            objectName: "openInboxSettingsButton"
            symbol: "settings"
            tooltipText: "Open GitHub Inbox settings"
            visible: panel._headerHovered
            onClicked: panel.openSettings()
        }

        SpinningActionButton {
            id: closeArea

            backgroundColor: Theme.withAlpha(Theme.surfaceContainer, PluginConstants.actionButtonBackgroundOpacity)
            buttonSize: PluginConstants.popoutHeaderButtonSizePx
            color: backgroundColor
            iconColor: closeArea.hovered ? Theme.primary : Theme.surfaceText
            iconSize: PluginConstants.popoutHeaderButtonIconSizePx
            objectName: "closeInboxButton"
            symbol: "close"
            tooltipText: "Close inbox"
            visible: panel._headerHovered
            onClicked: panel.closePopout()
        }

        Behavior on opacity {
            NumberAnimation {
                duration: PluginConstants.popoutHeaderFadeDurationMs
            }

        }

    }

    DFlickable {
        id: groupedFlick

        anchors.bottom: filterBar.visible ? filterBar.top : parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        contentHeight: groupsColumn.implicitHeight
        contentWidth: width
        fadeEdges: false
        objectName: "inboxMessageScroller"
        visible: panel.tokenConfigured && !panel.hasBlockingError && (panel.hasDisplayedMessages || panel.isLoading)

        Column {
            id: groupsColumn

            spacing: Theme.spacingS
            width: groupedFlick.width

            GroupingView {
                authorsByThread: panel.authorsByThread
                groupingModel: repoGrouping
                groups: panel.groupingMode === GroupingMode.ByRepository ? repoGrouping.groups : []
                height: visible ? implicitHeight : 0
                isBusy: panel.anyBusy
                objectName: "repoGroupingView"
                showAuthorInfo: panel.showAuthorInfo
                showRepositoryHeaders: true
                titleLines: panel.titleLines
                visible: panel.groupingMode === GroupingMode.ByRepository
                width: groupsColumn.width
                onClosePopout: panel.closePopout()
                onMarkGroupDone: function(items) {
                    panel.markRepoDone(items);
                }
                onMarkGroupRead: function(items) {
                    panel.markRepoRead(items);
                }
                onMarkThreadDone: function(threadId) {
                    panel.markThreadDone(threadId);
                }
                onMarkThreadRead: function(threadId) {
                    panel.markThreadRead(threadId);
                }
                onMarkThreadReadAfterOpen: function(threadId) {
                    panel.markThreadReadAfterOpen(threadId);
                }
                onMarkThreadUnread: function(threadId) {
                    panel.markThreadUnread(threadId);
                }
                onRequestThreadAuthors: function(threadId, subjectApiUrl, subjectType) {
                    panel.requestThreadAuthors(threadId, subjectApiUrl, subjectType);
                }
            }

            GroupingView {
                authorsByThread: panel.authorsByThread
                groupingModel: dateGrouping
                groups: panel.groupingMode === GroupingMode.ByDate ? dateGrouping.groups : []
                height: visible ? implicitHeight : 0
                isBusy: panel.anyBusy
                objectName: "dateGroupingView"
                showAuthorInfo: panel.showAuthorInfo
                showRepositoryHeaders: false
                titleLines: panel.titleLines
                visible: panel.groupingMode === GroupingMode.ByDate
                width: groupsColumn.width
                onClosePopout: panel.closePopout()
                onMarkGroupDone: function(items) {
                    panel.markDateGroupDone(items);
                }
                onMarkGroupRead: function(items) {
                    panel.markDateGroupRead(items);
                }
                onMarkThreadDone: function(threadId) {
                    panel.markThreadDone(threadId);
                }
                onMarkThreadRead: function(threadId) {
                    panel.markThreadRead(threadId);
                }
                onMarkThreadReadAfterOpen: function(threadId) {
                    panel.markThreadReadAfterOpen(threadId);
                }
                onMarkThreadUnread: function(threadId) {
                    panel.markThreadUnread(threadId);
                }
                onRequestThreadAuthors: function(threadId, subjectApiUrl, subjectType) {
                    panel.requestThreadAuthors(threadId, subjectApiUrl, subjectType);
                }
            }

        }

    }

    Item {
        id: filterBar

        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        height: filterRow.implicitHeight + Theme.spacingS + PluginConstants.popoutFilterBarVerticalPaddingDelta
        visible: panel.tokenConfigured && !panel.hasBlockingError
        z: panel.filterBarStackLevel

        Item {
            id: filterRow

            readonly property bool stacked: readGroup.implicitWidth + participatedGroup.implicitWidth + Theme.spacingS > width

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.topMargin: Theme.spacingS
            implicitHeight: stacked ? readGroup.implicitHeight + participatedGroup.implicitHeight + Theme.spacingS : Math.max(readGroup.implicitHeight, participatedGroup.implicitHeight)

            Row {
                id: readGroup

                anchors.left: parent.left
                anchors.top: parent.top
                spacing: Theme.spacingXS

                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    color: Theme.surfaceVariantText
                    font.pixelSize: Theme.fontSizeSmall
                    text: "Read"
                }

                DButtonGroup {
                    id: readFilterSegments

                    buttonHeight: PluginConstants.popoutFilterSegmentHeightPx
                    buttonPadding: Theme.spacingXS
                    checkEnabled: false
                    currentIndex: [FilterChoice.Yes, FilterChoice.No, FilterChoice.Both].indexOf(panel.readFilter)
                    minButtonWidth: Theme.fontSizeSmall * PluginConstants.popoutFilterSegmentMinWidthFontUnits
                    model: ["Yes", "No", "Both"]
                    objectName: "readFilterControl"
                    selectedColor: Theme.withAlpha(Theme.primary, PluginConstants.filterSelectionOpacity)
                    selectedContentColor: Theme.primary
                    size: PluginConstants.compactControlSize
                    unselectedColor: Theme.nestedSurface
                    unselectedContentColor: Theme.surfaceVariantText
                    onSelectionChanged: function(index, selected) {
                        if (selected)
                            panel.readFilterChangedByUser([FilterChoice.Yes, FilterChoice.No, FilterChoice.Both][index]);

                    }
                }

            }

            Row {
                id: participatedGroup

                anchors.right: parent.right
                spacing: Theme.spacingXS
                y: filterRow.stacked ? readGroup.implicitHeight + Theme.spacingS : 0

                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    color: Theme.surfaceVariantText
                    font.pixelSize: Theme.fontSizeSmall
                    text: "Participated"
                }

                DButtonGroup {
                    id: participationFilterSegments

                    buttonHeight: PluginConstants.popoutFilterSegmentHeightPx
                    buttonPadding: Theme.spacingXS
                    checkEnabled: false
                    currentIndex: [FilterChoice.Yes, FilterChoice.No, FilterChoice.Both].indexOf(panel.participationFilter)
                    minButtonWidth: Theme.fontSizeSmall * PluginConstants.popoutFilterSegmentMinWidthFontUnits
                    model: ["Yes", "No", "Both"]
                    objectName: "participationFilterControl"
                    selectedColor: Theme.withAlpha(Theme.primary, PluginConstants.filterSelectionOpacity)
                    selectedContentColor: Theme.primary
                    size: PluginConstants.compactControlSize
                    unselectedColor: Theme.nestedSurface
                    unselectedContentColor: Theme.surfaceVariantText
                    onSelectionChanged: function(index, selected) {
                        if (selected)
                            panel.participationFilterChangedByUser([FilterChoice.Yes, FilterChoice.No, FilterChoice.Both][index]);

                    }
                }

            }

        }

    }

    Column {
        anchors.centerIn: parent
        spacing: Theme.spacingM
        visible: !panel.tokenConfigured

        DIcon {
            anchors.horizontalCenter: parent.horizontalCenter
            color: Theme.surfaceVariantText
            name: "vpn_key"
            size: panel.tokenPromptIconSizePx
        }

        StyledText {
            anchors.horizontalCenter: parent.horizontalCenter
            color: Theme.surfaceVariantText
            font.pixelSize: Theme.fontSizeMedium
            text: ProvidersManager.activeProperties.displayName + " token required"
        }

        StyledText {
            anchors.horizontalCenter: parent.horizontalCenter
            color: Theme.surfaceVariantText
            font.pixelSize: Theme.fontSizeSmall
            horizontalAlignment: Text.AlignHCenter
            text: "Open Settings -> GitHub Inbox and add a token"
        }

    }

    Column {
        anchors.centerIn: parent
        spacing: Theme.spacingS
        visible: panel.tokenConfigured && panel.hasBlockingError
        width: parent.width - Theme.spacingXL

        DIcon {
            anchors.horizontalCenter: parent.horizontalCenter
            color: Theme.error
            name: "error_outline"
            size: panel.errorStateIconSizePx
        }

        StyledText {
            color: Theme.error
            font.pixelSize: Theme.fontSizeSmall
            horizontalAlignment: Text.AlignHCenter
            text: panel.errorMessage
            width: parent.width
            wrapMode: Text.WordWrap
        }

    }

    Column {
        anchors.centerIn: parent
        spacing: Theme.spacingM
        visible: panel.tokenConfigured && !panel.hasBlockingError && !panel.hasDisplayedMessages && panel.isLoading

        DIcon {
            anchors.horizontalCenter: parent.horizontalCenter
            color: Theme.primary
            name: "hourglass_top"
            size: panel.loadingStateIconSizePx
        }

        StyledText {
            anchors.horizontalCenter: parent.horizontalCenter
            color: Theme.surfaceVariantText
            font.pixelSize: Theme.fontSizeSmall
            text: "Loading messages..."
        }

    }

    Column {
        anchors.centerIn: parent
        spacing: Theme.spacingM
        visible: panel.tokenConfigured && !panel.hasBlockingError && !panel.hasDisplayedMessages && !panel.isLoading

        DIcon {
            anchors.horizontalCenter: parent.horizontalCenter
            color: Theme.surfaceVariantText
            name: "notifications_none"
            size: panel.emptyStateIconSizePx
        }

        StyledText {
            anchors.horizontalCenter: parent.horizontalCenter
            color: Theme.surfaceVariantText
            font.pixelSize: Theme.fontSizeMedium
            text: "No messages"
        }

        StyledText {
            anchors.horizontalCenter: parent.horizontalCenter
            color: Theme.surfaceVariantText
            font.pixelSize: Theme.fontSizeSmall
            text: "Your " + ProvidersManager.activeProperties.displayName + " inbox is clear"
        }

    }

}
