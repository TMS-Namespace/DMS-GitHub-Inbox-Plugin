// SettingsService.qml - dependency validation and token persistence for the active provider.
import "../.."
import "../../../JS/Helpers/Cache/CacheCommands.js" as CacheCommands
import "../../../JS/Helpers/Cache/LocalPaths.js" as LocalPaths
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Io

Item {
    id: service

    // The folder that holds the plugin's cache, as the cache service resolves it; empty until the lookup finishes or when it fails.
    property string cacheRootPath: ""
    property bool _tokenEdited: false
    property bool _tokenEditing: false
    property bool dependenciesChecked: false
    readonly property bool dependenciesReady: dependenciesChecked && missingDependencies.length === 0
    property string displayedTokenValidationError: ""
    property var missingDependencies: []
    property var pluginService: null
    readonly property var providerApi: ProvidersManager.activeApi
    // Commands the host needs, followed by the commands the active provider's requests run.
    readonly property var requiredCommands: [PluginConstants.shellInterpreter, "secret-tool", "file", "cp", "find", "mkdir", "cat", "rm", "env", "sleep"].concat(ProvidersManager.activeProperties.requiredCommands || [])
    property bool tokenSaveFailed: false
    property string tokenStatusMessage: ""
    readonly property string tokenValidationError: providerApi ? providerApi.validateCredential(tokenValue) : "Token validation is unavailable. Reload the plugin."
    property string tokenValue: ""

    // Probe required commands before the settings controls are enabled.
    function checkDependencies() {
        if (dependencyCheck.running)
            return ;

        dependencyCheck.output = "";
        dependencyCheck.command = [PluginConstants.shellInterpreter, LocalPaths.fromUrl(Qt.resolvedUrl("../Scripts/CheckDependencies.sh"))].concat(service.requiredCommands);
        dependencyCheck.running = true;
    }

    // Look up the cache folder with the same script and name the cache service uses, so the settings link opens the folder the widget writes.
    function resolveCacheRoot() {
        if (cacheRootProcess.running)
            return ;

        cacheRootProcess.output = "";
        cacheRootProcess.command = CacheCommands.buildCacheRootResolveCommand(LocalPaths.fromUrl(Qt.resolvedUrl("../Scripts/ResolveCacheRoot.sh")), PluginConstants.cacheRootDirectoryName);
        cacheRootProcess.running = true;
    }

    // Ignore focus changes without edits and duplicate completion signals from the native field.
    function finishTokenEdit(value) {
        if (_tokenEditing)
            persistToken(value);

    }

    // Start at most one keyring lookup and deliver its result through the service signals.
    function loadToken() {
        secretStore.loadToken();
    }

    // Commit the draft only after editing finishes; empty input requests keyring removal.
    function persistToken(value) {
        _tokenEdited = true;
        _tokenEditing = false;
        let trimmed = String(value || "").trim();
        tokenValue = trimmed;
        displayedTokenValidationError = tokenValidationError;
        tokenSaveFailed = false;
        tokenStatusMessage = "";
        if (tokenValidationError)
            return ;

        if (trimmed)
            secretStore.storeToken(trimmed);
        else
            secretStore.clearToken();
    }

    // Validate every edit without normalizing the draft or writing it to the keyring.
    function updateTokenDraft(value) {
        _tokenEdited = true;
        _tokenEditing = true;
        tokenValue = value;
        displayedTokenValidationError = tokenValidationError;
        tokenSaveFailed = false;
        tokenStatusMessage = "";
    }

    Process {
        id: dependencyCheck

        property string output: ""

        onExited: (exitCode) => {
            service.missingDependencies = exitCode === 0 ? dependencyCheck.output.split("\n").filter((name) => {
                return name.length > 0;
            }) : service.requiredCommands;
            service.dependenciesChecked = true;
            dependencyCheck.output = "";
        }

        stdout: SplitParser {
            onRead: (line) => {
                return dependencyCheck.output += line + "\n";
            }
        }

    }

    Process {
        id: cacheRootProcess

        property string output: ""

        onExited: (exitCode) => {
            service.cacheRootPath = exitCode === 0 ? cacheRootProcess.output.trim() : "";
            cacheRootProcess.output = "";
        }

        stdout: SplitParser {
            onRead: (line) => {
                return cacheRootProcess.output += line + "\n";
            }
        }

    }

    SecretStore {
        id: secretStore

        objectName: "settingsSecretStore"
        pluginService: service.pluginService
        onTokenCleared: function(success, message) {
            if (service._tokenEditing)
                return ;

            service.tokenSaveFailed = !success;
            service.tokenStatusMessage = message;
        }
        onTokenLoaded: function(token) {
            if (service._tokenEdited)
                return ;

            service.tokenValue = token || "";
            service.tokenSaveFailed = false;
            if (!token && statusMessage)
                service.tokenStatusMessage = statusMessage;

        }
        onTokenStored: function(success, message) {
            if (service._tokenEditing || (success && token !== service.tokenValue))
                return ;

            service.tokenSaveFailed = !success;
            service.tokenStatusMessage = message;
        }
    }

}
