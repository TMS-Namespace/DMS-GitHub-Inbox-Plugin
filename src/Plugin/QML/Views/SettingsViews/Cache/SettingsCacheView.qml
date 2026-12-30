// SettingsCacheView.qml - collapsed-by-default cache maintenance using native Dux settings controls, with a link that opens the cache folder in the file manager.
pragma ComponentBehavior: Bound

import "../../.."
import "../../../../JS/Helpers/Cache/LocalPaths.js" as LocalPaths
import QtQuick
import qs.Common
import qs.DCommon.Widgets

SettingsSection {
    id: cacheView

    // The folder that holds the cache; empty until the settings page has looked it up, which keeps the link inactive.
    property string cachePath: ""

    signal clearCacheRequested()

    description: "Inbox messages, author details, and avatars are cached locally for faster loading."
    iconName: "cleaning_services"
    sectionName: "cacheSettingsSection"
    title: "CleanUp"

    DButton {
        maximumWidth: cacheView.width
        objectName: "clearCacheButton"
        text: "Clear Cache"
        onClicked: cacheView.clearCacheRequested()
    }

    Column {
        spacing: Theme.spacingXS
        width: cacheView.width

        StyledText {
            color: Theme.surfaceVariantText
            font.pixelSize: Theme.fontSizeSmall
            text: "Cache folder"
            width: parent.width
        }

        StyledText {
            // The path doubles as the link: a click opens the folder, so the user can see or remove the files.
            color: cacheView.cachePath !== "" ? Theme.primary : Theme.surfaceVariantText
            font.pixelSize: Theme.fontSizeSmall
            font.underline: cacheView.cachePath !== ""
            objectName: "cacheFolderLink"
            text: cacheView.cachePath !== "" ? cacheView.cachePath : "Locating the cache folder..."
            width: parent.width
            wrapMode: Text.WrapAnywhere

            MouseArea {
                anchors.fill: parent
                cursorShape: cacheView.cachePath !== "" ? Qt.PointingHandCursor : Qt.ArrowCursor
                enabled: cacheView.cachePath !== ""
                objectName: "cacheFolderLinkArea"
                onClicked: Qt.openUrlExternally(LocalPaths.toUrl(cacheView.cachePath))
            }

        }

    }

}
