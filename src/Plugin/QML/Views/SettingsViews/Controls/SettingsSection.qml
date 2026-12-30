// SettingsSection.qml - collapsible settings group with an icon inside its header.
import QtQuick
import qs.Common
import qs.DCommon.Widgets

Item {
    id: settingsSection

    // Header height used when the Dux theme does not provide listItemHeight.
    readonly property int fallbackHeaderHeightPx: 56
    default property alias content: section.content
    property alias description: section.description
    property alias expanded: section.expanded
    // Dux section header height; the fallback covers hosts whose theme does not provide it.
    readonly property real headerHeight: Theme.listItemHeight || settingsSection.fallbackHeaderHeightPx
    required property string iconName
    property alias sectionName: section.objectName
    required property string title

    // Open or close the section as a click on its header does.
    function toggle() {
        section.toggle();
    }

    height: implicitHeight
    implicitHeight: section.implicitHeight
    width: parent.width

    DCollapsibleSection {
        id: section

        // Dux sections have no leading icon slot; the spaces leave room for the icon laid over the header.
        title: "\u2003\u2003" + settingsSection.title
        width: parent.width
    }

    DIcon {
        color: Theme.surfaceText
        enabled: false
        name: settingsSection.iconName
        objectName: "settingsSectionIcon"
        size: Theme.iconSize
        x: Theme.spacingL
        y: (settingsSection.headerHeight - height) / 2
    }

}
