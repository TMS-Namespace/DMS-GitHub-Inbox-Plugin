// DSlider.qml - stand-in for the host's integer slider, built on the same Qt control base.

import QtQuick
import QtQuick.Templates as Templates

Templates.Control {
    property int maximum: 100
    property int minimum: 0
    property bool upDownKeysStep: true
    property int value: 50

    signal sliderValueChanged(int newValue)

    implicitHeight: 40
}
