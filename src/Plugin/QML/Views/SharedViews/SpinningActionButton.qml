// SpinningActionButton.qml - Dux action button whose icon turns once when the pointer enters it.
//
// The button draws its own icon: turning the whole button would also turn its badges, and
// the icon built into DActionButton cannot be reached. Set "symbol" instead of "iconName".
pragma ComponentBehavior: Bound

import "../.."
import QtQuick
import qs.Common
import qs.DCommon.Widgets

DActionButton {
    id: button

    // Header buttons keep their color while disabled; other buttons are dimmed.
    property bool keepColorWhenDisabled: false
    property string symbol: ""
    property bool symbolVisible: true

    // The native name falls back to iconName, which this button leaves empty.
    Accessible.name: tooltipText || symbol
    radius: width / 2
    onHoveredChanged: {
        if (hovered && enabled && !Theme.reduceMotion)
            spin.restart();

    }

    DIcon {
        id: icon

        anchors.centerIn: parent
        color: button.enabled || button.keepColorWhenDisabled ? button.iconColor : Theme.withAlpha(Theme.surfaceText, PluginConstants.disabledIconOpacity)
        name: button.symbol
        objectName: "buttonSymbol"
        size: button.iconSize
        visible: button.symbolVisible

        RotationAnimation on rotation {
            id: spin

            duration: Theme.expressiveDurations.expressiveDefaultSpatial
            easing.bezierCurve: Theme.expressiveCurves.expressiveDefaultSpatial
            easing.type: Easing.BezierSpline
            from: 0
            running: false
            to: PluginConstants.fullTurnDegrees
        }

    }

}
