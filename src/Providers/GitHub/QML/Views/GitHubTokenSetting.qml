// GitHubTokenSetting.qml - token entry and external token settings link.
pragma ComponentBehavior: Bound

import QtQuick
import qs.Common
import qs.DCommon.Widgets

Column {
    id: tokenSetting

    // Opacity of the token link icon and text while the pointer is not over them.
    readonly property real inactiveLinkOpacity: 0.7
    // Token field height, as a multiple of the medium font size.
    readonly property real tokenFieldHeightFontMultiple: 3
    property bool saveFailed: false
    property string statusMessage: ""
    property string tokenValue: ""

    signal tokenEdited(string value)
    signal tokenEditingFinished(string value)
    signal tokenHelpRequested()

    // Commit the draft once focus has really left the field, not merely moved between its inner inputs.
    function commitUnfocusedDraft() {
        if (!tokenInput.getActiveFocus())
            tokenSetting.tokenEditingFinished(tokenInput.text);

    }

    spacing: Theme.spacingM
    width: parent.width

    Item {
        height: githubRow.height
        width: githubRow.width

        Row {
            id: githubRow

            spacing: Theme.spacingXS

            DIcon {
                anchors.verticalCenter: parent.verticalCenter
                color: Theme.primary
                name: "link"
                opacity: tokenLinkArea.containsMouse ? 1.0 : tokenSetting.inactiveLinkOpacity
                size: Theme.fontSizeSmall
            }

            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                color: Theme.primary
                font.pixelSize: Theme.fontSizeSmall
                opacity: tokenLinkArea.containsMouse ? 1.0 : tokenSetting.inactiveLinkOpacity
                text: "Create classic token on GitHub"
            }

        }

        MouseArea {
            id: tokenLinkArea

            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            hoverEnabled: true
            onClicked: tokenSetting.tokenHelpRequested()
        }

    }

    Column {
        spacing: Theme.spacingXS
        width: parent.width

        StyledText {
            color: Theme.surfaceText
            font.pixelSize: Theme.fontSizeMedium
            font.weight: Font.Medium
            text: "GitHub Classic Token"
        }

        DTextField {
            id: tokenInput

            echoMode: passwordVisible ? TextInput.Normal : TextInput.Password
            height: Math.round(Theme.fontSizeMedium * tokenSetting.tokenFieldHeightFontMultiple)
            isError: tokenSetting.saveFailed
            objectName: "githubTokenInput"
            placeholderText: "ghp_..."
            showPasswordToggle: true
            width: parent.width
            Component.onCompleted: text = tokenSetting.tokenValue
            onAccepted: tokenSetting.tokenEditingFinished(text)
            // Masking the token moves focus between the field's inner inputs, which also ends editing.
            onEditingFinished: Qt.callLater(tokenSetting.commitUnfocusedDraft)
            // Dux 2.2 and newer emit no editingFinished while the token is masked, so focus loss also commits.
            onFocusStateChanged: (hasFocus) => {
                if (!hasFocus)
                    Qt.callLater(tokenSetting.commitUnfocusedDraft);

            }
            onTextEdited: {
                // Dux also emits this signal when a binding loads the saved token.
                if (text !== tokenSetting.tokenValue)
                    tokenSetting.tokenEdited(text);

            }

            Connections {
                // Synchronize committed values without rewriting identical drafts or moving the cursor.
                function onTokenValueChanged() {
                    if (tokenInput.text !== tokenSetting.tokenValue)
                        tokenInput.text = tokenSetting.tokenValue;

                }

                target: tokenSetting
            }

        }

        StyledText {
            color: tokenSetting.saveFailed ? Theme.error : Theme.surfaceVariantText
            font.pixelSize: Theme.fontSizeSmall
            objectName: "githubTokenStatus"
            text: tokenSetting.statusMessage
            visible: tokenSetting.statusMessage.length > 0
            width: parent.width
            wrapMode: Text.WordWrap
        }

    }

}
