// SettingsAuthenticationView.qml - the Authentication group, which holds the provider's credential form and forwards its token edits to the settings page.
pragma ComponentBehavior: Bound

import "../../.."
import QtQuick
import QtQuick.Layouts
import qs.Common

Column {
    id: authenticationView

    // The provider's credential form once it has loaded; read untyped because each provider supplies its own form.
    readonly property var credentialForm: credentialLoader.item
    property bool saveFailed: false
    property var tokenEditedCallback: null
    property string tokenStatusMessage: ""
    property string tokenValue: ""

    signal tokenEditingFinished(string value)

    spacing: Theme.spacingM
    width: parent.width

    SettingsSection {
        description: ProvidersManager.activeProperties.credentialDescription || ""
        iconName: "key"
        sectionName: "authenticationSettingsSection"
        title: "Authentication"

        Loader {
            id: credentialLoader

            Layout.fillWidth: true
            sourceComponent: ProvidersManager.activeEntry.credentialSettingsType
            // Bind the provider's credential form to this group once it has loaded.
            onLoaded: {
                authenticationView.credentialForm.saveFailed = Qt.binding(() => {
                    return authenticationView.saveFailed;
                });
                authenticationView.credentialForm.statusMessage = Qt.binding(() => {
                    return authenticationView.tokenStatusMessage;
                });
                authenticationView.credentialForm.tokenValue = Qt.binding(() => {
                    return authenticationView.tokenValue;
                });
                authenticationView.credentialForm.tokenEdited.connect((value) => {
                    if (authenticationView.tokenEditedCallback)
                        authenticationView.tokenEditedCallback(value);

                });
                authenticationView.credentialForm.tokenEditingFinished.connect((value) => {
                    return authenticationView.tokenEditingFinished(value);
                });
                authenticationView.credentialForm.tokenHelpRequested.connect(() => {
                    return Qt.openUrlExternally(ProvidersManager.activeProperties.credentialSettingsUrl);
                });
            }
        }

    }

}
