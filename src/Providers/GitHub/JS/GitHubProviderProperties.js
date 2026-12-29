// GitHubProviderProperties.js - declares GitHub endpoints, limits, credential storage and external commands.

.pragma library

// Fill the provider declaration with GitHub endpoints, request limits, retry policy and credential details.
function create(providerProperties) {
    var properties = providerProperties.create();
    properties.providerId = "github";
    properties.displayName = "GitHub";
    properties.apiBaseUrl = "https://api.github.com";
    properties.webBaseUrl = "https://github.com";
    properties.avatarsBaseUrl = "https://avatars.githubusercontent.com";
    properties.inboxPath = "/notifications";
    properties.threadPath = "/notifications/threads";
    properties.apiVersion = "2022-11-28";
    properties.avatarSizePx = 128;
    properties.messagesPerPage = 50;
    properties.minPollIntervalSeconds = 60;
    properties.defaultPollIntervalSeconds = 120;
    properties.defaultPageLimit = 5;
    properties.maximumPageLimit = 50;
    properties.maximumConcurrentRequests = 3;
    properties.maximumDisplayedAuthors = 3;
    properties.maximumAuthorUrlsPerThreadFetch = 8;
    properties.http2RetryCount = 2;
    properties.http2RetryDelayBaseSeconds = 1;
    properties.requestRetryCount = 2;
    properties.requestRetryMaxTimeSeconds = 45;
    properties.iconUrl = properties.webBaseUrl + "/favicon.ico";
    properties.credentialKey = "github-token";
    properties.credentialLabel = "DMS GitHub Inbox Token";
    properties.credentialSettingsUrl = properties.webBaseUrl + "/settings/tokens";
    properties.credentialDescription =
        "Use a GitHub classic personal access token with at least the 'notifications' scope.";
    properties.setupMessage = "Set your GitHub classic token in Settings";
    properties.requiredCommands = ["curl", "jq", "nice"];
    return properties;
}
