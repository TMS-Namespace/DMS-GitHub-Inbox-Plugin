// SettingsApiStatsView.qml - expandable API request statistics table.
pragma ComponentBehavior: Bound

import "../../.."
import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.DCommon.Widgets

SettingsSection {
    id: statsView

    // Opacity of the thin divider drawn under the statistics table header.
    readonly property real dividerOpacity: 0.5
    readonly property var rows: [{
        "scope": "Last refresh",
        "calls": ApiCallStats.lastSessionCalls > 0 ? ApiCallStats.lastSessionCalls.toString() : "-",
        "average": ApiCallStats.lastSessionCalls > 0 ? (ApiCallStats.lastSessionSleepDetected ? "-" : ApiCallStats.lastSessionDurationSeconds.toFixed(1) + "s") : "-",
        "refreshes": ApiCallStats.lastSessionCalls > 0 ? "1" : "-"
    }, {
        "scope": "Last hour",
        "calls": ApiCallStats.lastHourCalls > 0 ? ApiCallStats.lastHourCalls.toString() : "-",
        "average": ApiCallStats.lastHourRefreshCount > 0 ? ApiCallStats.lastHourAvgDurationSeconds.toFixed(1) + "s" : "-",
        "refreshes": ApiCallStats.lastHourRefreshCount > 0 ? ApiCallStats.lastHourRefreshCount.toString() : "-"
    }, {
        "scope": "All time",
        "calls": ApiCallStats.totalCalls > 0 ? ApiCallStats.totalCalls.toString() : "-",
        "average": ApiCallStats.totalRefreshCount > 0 ? ApiCallStats.totalAvgDurationSeconds.toFixed(1) + "s" : "-",
        "refreshes": ApiCallStats.totalRefreshCount > 0 ? ApiCallStats.totalRefreshCount.toString() : "-"
    }]

    iconName: "bar_chart"
    sectionName: "apiCallStatsView"
    title: "API Statistics"
    visible: PluginConstants.apiCallStatsEnabled

    Column {
        id: statsTable

        readonly property real averageColumnWidth: width * PluginConstants.settingsStatsAvgDurationColumnWidthRatio
        readonly property real callsColumnWidth: width * PluginConstants.settingsStatsCallsColumnWidthRatio
        readonly property real refreshesColumnWidth: width * PluginConstants.settingsStatsRefreshesColumnWidthRatio
        readonly property real scopeColumnWidth: width * PluginConstants.settingsStatsScopeColumnWidthRatio

        Layout.fillWidth: true
        spacing: Math.max(0, (Theme.spacingXXS || 0) + PluginConstants.settingsStatsRowSpacingDelta)
        topPadding: Theme.spacingXS

        Row {
            height: Theme.fontSizeSmall + PluginConstants.settingsStatsHeaderRowHeightDelta
            width: parent.width

            Repeater {
                model: [{
                    "text": "Scope",
                    "width": statsTable.scopeColumnWidth,
                    "alignment": Text.AlignLeft
                }, {
                    "text": "Calls",
                    "width": statsTable.callsColumnWidth,
                    "alignment": Text.AlignHCenter
                }, {
                    "text": "Avg sec",
                    "width": statsTable.averageColumnWidth,
                    "alignment": Text.AlignHCenter
                }, {
                    "text": "Refreshes",
                    "width": statsTable.refreshesColumnWidth,
                    "alignment": Text.AlignHCenter
                }]

                delegate: StyledText {
                    required property var modelData

                    color: Theme.surfaceVariantText
                    font.pixelSize: Theme.fontSizeSmall + PluginConstants.settingsStatsFontSizeDelta
                    font.weight: Font.Medium
                    horizontalAlignment: modelData.alignment
                    text: modelData.text
                    width: modelData.width
                }

            }

        }

        Rectangle {
            color: Theme.outlineVariant
            height: 1
            opacity: statsView.dividerOpacity
            width: parent.width
        }

        Repeater {
            model: statsView.rows

            delegate: Row {
                id: statsRow

                required property var modelData

                height: Theme.fontSizeSmall + PluginConstants.settingsStatsDataRowHeightDelta
                width: statsTable.width

                StyledText {
                    color: Theme.surfaceText
                    font.pixelSize: Theme.fontSizeSmall
                    text: statsRow.modelData.scope
                    width: statsTable.scopeColumnWidth
                }

                StyledText {
                    color: Theme.surfaceText
                    font.pixelSize: Theme.fontSizeSmall
                    horizontalAlignment: Text.AlignHCenter
                    objectName: "apiStatsCalls-" + statsRow.modelData.scope
                    text: statsRow.modelData.calls
                    width: statsTable.callsColumnWidth
                }

                StyledText {
                    color: Theme.surfaceText
                    font.pixelSize: Theme.fontSizeSmall
                    horizontalAlignment: Text.AlignHCenter
                    objectName: "apiStatsDuration-" + statsRow.modelData.scope
                    text: statsRow.modelData.average
                    width: statsTable.averageColumnWidth
                }

                StyledText {
                    color: Theme.surfaceText
                    font.pixelSize: Theme.fontSizeSmall
                    horizontalAlignment: Text.AlignHCenter
                    text: statsRow.modelData.refreshes
                    width: statsTable.refreshesColumnWidth
                }

            }

        }

    }

}
