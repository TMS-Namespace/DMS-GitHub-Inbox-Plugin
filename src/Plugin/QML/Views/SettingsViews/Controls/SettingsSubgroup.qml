// SettingsSubgroup.qml - a settings subgroup shown as a rounded card with a heading above its controls; it always stays open.
pragma ComponentBehavior: Bound

import QtQuick
import qs.Common
import qs.DCommon.Widgets

Rectangle {
    id: subgroup

    // The controls of the subgroup, placed under its heading.
    default property alias content: controls.data
    required property string title

    color: Theme.surfaceContainerHigh
    implicitHeight: body.implicitHeight + Theme.spacingM * 2
    radius: Theme.cornerRadius
    width: parent.width

    Column {
        id: body

        anchors.left: parent.left
        anchors.margins: Theme.spacingM
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: Theme.spacingM

        StyledText {
            color: Theme.surfaceText
            font.pixelSize: Theme.fontSizeMedium
            font.weight: Font.Bold
            text: subgroup.title
        }

        Column {
            id: controls

            spacing: Theme.spacingM
            width: parent.width
        }

    }

}
