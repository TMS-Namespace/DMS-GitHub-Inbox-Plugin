// DToggle.qml - headless stand-in for the host's on or off switch, declaring the properties and signal the plugin uses.
import QtQuick

Item {
    property bool checked: false
    property string description: ""
    property string text: ""

    signal toggled(bool checked)

    implicitHeight: 40
    implicitWidth: 60
}
