// GitHubConstants.js - request, response-protocol and policy values that only the GitHub provider uses.

.pragma library

.import "../../../Plugin/JS/Helpers/PluginJsConstants.js" as PluginJsConstants

// Return the GitHub transport and protocol values as one independent object; the host never reads them.
function create() {
    return {
        acceptHeader: "application/vnd.github+json",
        apiVersionHeaderName: "X-GitHub-Api-Version",
        connectTimeoutSeconds: 10,
        maxTimeSeconds: 20,
        statusCodeFormat: "%{http_code}",
        successStatusMin: 200,
        successStatusExclusiveMax: 300,
        fetchSplitToken: "__GH_PARTICIPATING_SPLIT__",
        authorSplitToken: "__GH_AUTHOR_SPLIT__",
        messagesParseChunkSize: 40,
        authorFetchPerPageQuery: "per_page=100",
        avatarDownloadConnectTimeoutSeconds: 10,
        avatarDownloadMaxTimeSeconds: 30,
        avatarDownloadRetryDelayMs: PluginJsConstants.millisecondsPerSecond,
        authorCommandPriority: 10,
        shellInterpreter: PluginJsConstants.shellInterpreter,
        millisecondsPerSecond: PluginJsConstants.millisecondsPerSecond
    };
}
