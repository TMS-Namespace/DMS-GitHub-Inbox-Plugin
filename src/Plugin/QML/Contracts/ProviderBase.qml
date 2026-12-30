// ProviderBase.qml - abstract QML entry point that every git provider exports; it supplies the provider's resolved resources and components.
import QtQml

QtObject {
    // The settings component where the user stores the provider credential.
    property Component credentialSettingsType: null
    // The icon file used when the provider's own icon cannot be loaded.
    property url iconSource: ""
    // The WorkerScript that parses the provider's inbox and participant payloads.
    property url parserWorkerSource: ""
    // Local paths of the provider's scripts, keyed by role, resolved by the provider's QML entry.
    property var scriptPaths: ({
    })
}
