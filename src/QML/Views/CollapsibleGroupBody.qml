// CollapsibleGroupBody.qml - message list of a group card, animated when it opens or closes.
//
// The motion matches the collapsible groups of the Dux settings page. Only the open
// fraction is animated, so changes to the rows themselves apply immediately.

pragma ComponentBehavior: Bound

import QtQuick
import qs.Common

Item {
    id: body

    default property alias content: rows.data
    property bool expanded: false
    property real openFraction: expanded ? 1 : 0

    clip: true
    enabled: expanded
    // The easing curve overshoots, which must not produce a negative height.
    height: Math.max(0, rows.implicitHeight * openFraction)
    opacity: Math.max(0, Math.min(1, openFraction))
    visible: expanded || height > 0

    Behavior on openFraction {
        NumberAnimation {
            duration: Theme.expressiveDurations.expressiveDefaultSpatial
            easing.bezierCurve: Theme.expressiveCurves.expressiveDefaultSpatial
            easing.type: Easing.BezierSpline
        }
    }

    Column {
        id: rows

        spacing: Theme.spacingXS
        width: body.width
    }
}
