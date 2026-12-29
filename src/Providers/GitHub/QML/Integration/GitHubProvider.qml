// GitHubProvider.qml - the only QML entry point the plugin uses for GitHub; it resolves the local script and worker paths and supplies the provider's components.
import "../../../../Plugin/JS/Helpers/Cache/LocalPaths.js" as LocalPaths
import "../../../../Plugin/QML/Contracts"
import "../Views"
import QtQml

ProviderBase {
    iconSource: Qt.resolvedUrl("../../../../../images/github-mark.svg")
    parserWorkerSource: Qt.resolvedUrl("../../JS/InboxParserBackgroundWorker.js")
    scriptPaths: ({
        "fetchInbox": LocalPaths.fromUrl(Qt.resolvedUrl("Scripts/FetchInbox.sh")),
        "fetchAuthors": LocalPaths.fromUrl(Qt.resolvedUrl("Scripts/FetchAuthors.sh")),
        "extractAuthors": LocalPaths.fromUrl(Qt.resolvedUrl("Scripts/ExtractAuthors.sh")),
        "extractAuthorsFilter": LocalPaths.fromUrl(Qt.resolvedUrl("Scripts/ExtractAuthors.jq"))
    })

    credentialSettingsType: Component {
        GitHubTokenSetting {
        }

    }

}
