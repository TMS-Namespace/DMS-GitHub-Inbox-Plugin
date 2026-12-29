// ProvidersManager.qml - registers the git providers, validates each one and exposes the active provider's facade and components.
pragma Singleton

import "../../../../Providers/GitHub/JS/Integration/GitHubProvider.js" as GitHubProviderModule
import "../../../../Providers/GitHub/QML/Integration"
import "../../../JS/Contracts/ProviderType.js" as ProviderType
import "../../../JS/Helpers/Providers/ProviderRegistry.js" as ProviderRegistry
import QtQuick

QtObject {
    id: manager

    // The validated facade for GitHub, or the reason it could not load.
    readonly property var _github: ProviderRegistry.createProvider(GitHubProviderModule.create(), {
        "scripts": githubEntry.scriptPaths
    })
    // The provider the widget uses; a single active provider is selected until the settings choose between several.
    readonly property var activeApi: _github.api
    readonly property var activeAuthorTools: activeApi ? activeApi.authorTools : null
    readonly property var activeEntry: githubEntry
    readonly property var activeProperties: _github.properties || ({
    })
    // The QML entry of GitHub; the host reads its icon, credential settings and worker paths, never its files.
    readonly property GitHubProvider githubEntry: GitHubProvider {
    }

    readonly property var loadErrors: _github.error ? [_github.error] : []

    // Return the validated API for a provider identifier, or null when that provider is unknown or did not load.
    function getProviderApi(providerId) {
        return providerId === ProviderType.GitHub ? activeApi : null;
    }

}
