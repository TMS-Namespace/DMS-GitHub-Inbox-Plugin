// SettingsContentView.qml - composes the settings groups in page order and passes the token state to the Authentication group.
pragma ComponentBehavior: Bound

import "../.."
import QtQuick
import qs.Common

Column {
    id: settingsColumn

    // The provider's credential form once it has loaded; read untyped because each provider supplies its own form.
    readonly property var credentialForm: authenticationGroup.credentialForm
    property alias cachePath: cacheGroup.cachePath
    property alias saveFailed: authenticationGroup.saveFailed
    property alias tokenEditedCallback: authenticationGroup.tokenEditedCallback
    property alias tokenStatusMessage: authenticationGroup.tokenStatusMessage
    property alias tokenValue: authenticationGroup.tokenValue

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

    SettingsAuthenticationView {
        id: authenticationGroup

        onTokenEditingFinished: (value) => {
            return settingsColumn.tokenEditingFinished(value);
        }
    }

    SettingsPreferencesView {
    }

    SettingsAutomationView {
    }

    SettingsCacheView {
        id: cacheGroup

        onClearCacheRequested: settingsColumn.clearCacheRequested()
    }

    SettingsApiStatsView {
    }

}
