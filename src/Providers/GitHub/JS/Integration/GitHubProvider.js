// GitHubProvider.js - the only JavaScript entry point the plugin uses for the GitHub provider.

.pragma library
.import "../../../../Plugin/JS/Contracts/ProviderBase.js" as Base
.import "../GitHubHelpers.js" as GitHubHelpers
.import "../GitHubProviderApi.js" as GitHubProviderApi
.import "../GitHubProviderProperties.js" as GitHubProviderProperties
.import "../../../../Plugin/JS/Contracts/ProviderProperties.js" as ProviderProperties

var GitHubProvider = class GitHubProvider extends Base.ProviderBase {
    // Return the identifier saved with each GitHub account entry.
    typeId() {
        return "github";
    }
    // Declare GitHub endpoints, limits, credential storage and required commands.
    createProperties() {
        return GitHubProviderProperties.create(ProviderProperties);
    }
    // Build the GitHub API from its declaration and the QML-resolved script paths.
    createApi(properties, runtime) {
        return GitHubProviderApi.create(properties, GitHubHelpers, runtime);
    }
};

// Create the entry point the host's provider registry calls.
function create() {
    return new GitHubProvider();
}
