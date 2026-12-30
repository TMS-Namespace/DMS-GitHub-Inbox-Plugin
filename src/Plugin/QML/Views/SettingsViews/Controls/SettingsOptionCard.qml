// SettingsOptionCard.qml - a rounded card that keeps one option's toggle and the number it controls together, so they read as one choice.
pragma ComponentBehavior: Bound

import QtQuick
import qs.Common

Rectangle {
    id: optionCard

    // The toggle and the controls that belong to it, stacked inside the card.
    default property alias content: body.data

    color: Theme.surfaceContainer
    implicitHeight: body.implicitHeight + Theme.spacingM * 2
    radius: Theme.cornerRadius
    width: parent.width

    Column {
        id: body

        anchors.left: parent.left
        anchors.margins: Theme.spacingM
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: Theme.spacingS
    }

}
