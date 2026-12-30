// SettingsContentView.qml - composes the settings sections and persistence controls.
pragma ComponentBehavior: Bound

import "../.."
import QtQuick
import QtQuick.Layouts
import qs.Common

Column {
    id: settingsColumn

    // The provider's credential form once it has loaded; read untyped because each provider supplies its own form.
    readonly property var credentialForm: credentialLoader.item
    property bool saveFailed: false
    property var tokenEditedCallback: null
    property string tokenStatusMessage: ""
    property string tokenValue: ""

    signal clearCacheRequested()
    signal tokenEditingFinished(string value)

    // Refresh displayed host controls after the settings service is attached.
    function loadSettings() {
        for (let child of children) if (child.loadValue) {
            child.loadValue();
        }
    }

    spacing: Theme.spacingM
    width: parent.width

    SettingsIntroView {
    }

    SettingsSection {
        description: ProvidersManager.activeProperties.credentialDescription || ""
        iconName: "key"
        sectionName: "authenticationSettingsSection"
        title: "Authentication"

        Loader {
            id: credentialLoader

            Layout.fillWidth: true
            sourceComponent: ProvidersManager.activeEntry.credentialSettingsType
            // Bind the provider's credential form to this settings column once it has loaded.
            onLoaded: {
                settingsColumn.credentialForm.saveFailed = Qt.binding(() => {
                    return settingsColumn.saveFailed;
                });
                settingsColumn.credentialForm.statusMessage = Qt.binding(() => {
                    return settingsColumn.tokenStatusMessage;
                });
                settingsColumn.credentialForm.tokenValue = Qt.binding(() => {
                    return settingsColumn.tokenValue;
                });
                settingsColumn.credentialForm.tokenEdited.connect((value) => {
                    if (settingsColumn.tokenEditedCallback)
                        settingsColumn.tokenEditedCallback(value);

                });
                settingsColumn.credentialForm.tokenEditingFinished.connect((value) => {
                    return settingsColumn.tokenEditingFinished(value);
                });
                settingsColumn.credentialForm.tokenHelpRequested.connect(() => {
                    return Qt.openUrlExternally(ProvidersManager.activeProperties.credentialSettingsUrl);
                });
            }
        }

    }

    SettingsPreferencesView {
    }

    SettingsCacheView {
        onClearCacheRequested: settingsColumn.clearCacheRequested()
    }

    SettingsApiStatsView {
    }

}
