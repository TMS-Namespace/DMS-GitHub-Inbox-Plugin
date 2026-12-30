// SettingsToggleSection.qml - collapsible settings group shown as a rounded card whose header holds a persisted on or off switch; turning the switch on opens the group.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.DCommon.Widgets

Rectangle {
    id: toggleSection

    // Turn the arrow of the header by this angle when the group is open, pointing it up.
    readonly property int expandedArrowRotationDegrees: 180
    // Controls of the group; they are shown only while the group is open.
    default property alias content: contentColumn.data
    property bool defaultValue: false
    property string description: ""
    // Whether the group is open; a click on the header or on the switch being turned on opens it.
    property bool expanded: false
    required property string settingKey
    required property string title
    // The saved on or off state, which the switch shows and the controls inside the group depend on.
    property bool value: defaultValue

    // Find the host settings page at or above the candidate; it saves and loads plugin values.
    function findSettings(candidate) {
        return !candidate || (candidate.saveValue && candidate.loadValue) ? candidate : findSettings(candidate.parent);
    }

    // Show the saved state, or the default when nothing is saved yet.
    function loadValue() {
        let settings = findSettings(parent);
        value = settings ? settings.loadValue(settingKey, defaultValue) : defaultValue;
    }

    // Save the state the user chose; turning the group on also opens it, so its options are at hand.
    function changeValue(nextValue) {
        value = nextValue;
        if (nextValue)
            expanded = true;

        let settings = findSettings(parent);
        if (settings)
            settings.saveValue(settingKey, nextValue);

    }

    color: Theme.surfaceContainer
    implicitHeight: body.implicitHeight
    radius: Theme.cornerRadius
    width: parent.width
    Component.onCompleted: loadValue()

    Column {
        id: body

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top

        Item {
            id: header

            implicitHeight: headerRow.implicitHeight + Theme.spacingM * 2
            width: parent.width

            // The header background opens and closes the group; it sits under the row, so the switch still receives its own clicks.
            MouseArea {
                anchors.fill: parent
                objectName: "settingsToggleSectionHeader"
                onClicked: toggleSection.expanded = !toggleSection.expanded
            }

            RowLayout {
                id: headerRow

                anchors.left: parent.left
                anchors.leftMargin: Theme.spacingM
                anchors.right: parent.right
                anchors.rightMargin: Theme.spacingM
                anchors.verticalCenter: parent.verticalCenter
                spacing: Theme.spacingM

                DIcon {
                    color: Theme.surfaceText
                    name: "expand_more"
                    rotation: toggleSection.expanded ? toggleSection.expandedArrowRotationDegrees : 0
                    size: Theme.iconSize
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Theme.spacingXS

                    StyledText {
                        color: Theme.surfaceText
                        font.pixelSize: Theme.fontSizeMedium
                        font.weight: Font.Medium
                        text: toggleSection.title
                    }

                    StyledText {
                        Layout.fillWidth: true
                        color: Theme.surfaceVariantText
                        font.pixelSize: Theme.fontSizeSmall
                        text: toggleSection.description
                        visible: toggleSection.description !== ""
                        wrapMode: Text.WordWrap
                    }

                }

                DToggle {
                    checked: toggleSection.value
                    objectName: "settingsToggleSectionSwitch"
                    onToggled: (nextChecked) => {
                        toggleSection.changeValue(nextChecked);
                    }
                }

            }

        }

        // The controls area, shown only while the group is open; its padding keeps the controls off the card edge.
        Item {
            id: openArea

            implicitHeight: contentColumn.implicitHeight + Theme.spacingM * 2
            visible: toggleSection.expanded
            width: parent.width

            Column {
                id: contentColumn

                anchors.left: parent.left
                anchors.leftMargin: Theme.spacingM
                anchors.right: parent.right
                anchors.rightMargin: Theme.spacingM
                anchors.top: parent.top
                anchors.topMargin: Theme.spacingM
                spacing: Theme.spacingM
            }

        }

    }

}
