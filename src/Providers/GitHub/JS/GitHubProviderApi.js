// GitHubProviderApi.js - builds GitHub requests, reads their results and answers the host's provider questions.
// Every request is returned as {command, stdin}: the host runs the command and writes stdin, and never formats a credential itself.

.pragma library
.import "../../../Plugin/JS/Contracts/ProviderApi.js" as ProviderApi
.import "./AuthorTools.js" as AuthorTools
.import "./GitHubConstants.js" as GitHubConstants
.import "./GitHubSubjectRules.js" as GitHubSubjectRules

// Build the provider API from its declaration, its helpers and the local script paths its QML entry resolved.
function create(properties, helpers, runtime) {
    var api = ProviderApi.create();
    var constants = GitHubConstants.create();
    var scripts = runtime.scripts;
    api.providerId = properties.providerId;
    api.properties = properties;

    // Retry values shared by every request this provider builds.
    function retryPolicy() {
        return {
            retryCount: properties.requestRetryCount,
            maximumRetryTimeSeconds: properties.requestRetryMaxTimeSeconds,
            http2RetryCount: properties.http2RetryCount,
            http2RetryDelayBaseSeconds: properties.http2RetryDelayBaseSeconds
        };
    }
    // Curl retry flags built from the declared policy.
    function curlRetryArguments() {
        var policy = retryPolicy();
        return [
            "--retry",
            String(policy.retryCount),
            "--retry-connrefused",
            "--retry-max-time",
            String(policy.maximumRetryTimeSeconds)
        ];
    }
    // Keep only nonempty URLs so a missing endpoint never becomes an empty command argument.
    function nonBlank(urls) {
        var result = [];
        for (var index = 0; index < (urls || []).length; index++) if (urls[index]) result.push(urls[index]);
        return result;
    }
    // Read the last numeric stderr marker, returning zero when it is absent or invalid.
    function readMarker(lines, marker) {
        var source = lines || [];
        for (var index = source.length - 1; index >= 0; index--) {
            var line = String(source[index] || "").trim();
            if (line.indexOf(marker) !== 0) continue;
            var value = parseInt(line.substring(marker.length));
            return isNaN(value) ? 0 : value;
        }
        return 0;
    }
    // Build the notifications endpoint that the inbox fetch and the mark-all-read action share.
    function buildInboxUrl() {
        return properties.apiBaseUrl + properties.inboxPath;
    }
    // Build a repository API URL from validated owner, repository and path segments.
    function buildRepositoryApiUrl(repositoryFullName, resourcePath) {
        var parts = String(repositoryFullName || "").split("/");
        var path = String(resourcePath || "").replace(/^\/+|\/+$/g, "");
        if (
            parts.length !== 2 ||
            !/^[A-Za-z\d_.-]+$/.test(parts[0]) ||
            !/^[A-Za-z\d_.-]+$/.test(parts[1]) ||
            parts[0] === "." ||
            parts[0] === ".." ||
            parts[1] === "." ||
            parts[1] === ".." ||
            !/^[A-Za-z\d_./-]+$/.test(path)
        )
            return "";
        var pathSegments = path.split("/");
        for (var index = 0; index < pathSegments.length; index++)
            if (!pathSegments[index] || pathSegments[index] === "." || pathSegments[index] === "..") return "";

        return (
            properties.apiBaseUrl +
            "/repos/" +
            encodeURIComponent(parts[0]) +
            "/" +
            encodeURIComponent(parts[1]) +
            "/" +
            path
        );
    }
    // Build one authenticated mutation: the token travels as the first stdin line, never as an argument.
    function mutationRequest(token, method, url, payloadJson) {
        var command = [
            "curl",
            "-sS",
            "-o",
            "/dev/null",
            "-w",
            constants.statusCodeFormat,
            "--connect-timeout",
            String(constants.connectTimeoutSeconds),
            "--max-time",
            String(constants.maxTimeSeconds),
            "-X",
            method,
            "-H",
            "Accept: " + constants.acceptHeader,
            "-H",
            constants.apiVersionHeaderName + ": " + properties.apiVersion,
            "-H",
            "@-"
        ].concat(curlRetryArguments());
        if (payloadJson) command.push("-H", "Content-Type: application/json", "-d", payloadJson);
        command.push(url);
        return { command: command, stdin: "Authorization: token " + String(token || "") + "\n" };
    }

    api.authorTools = AuthorTools.create(api, properties, constants.authorFetchPerPageQuery);
    var subjectRules = GitHubSubjectRules.create(api.authorTools, {
        webBaseUrl: properties.webBaseUrl,
        maxAuthorsDisplayedPerMessage: properties.maximumDisplayedAuthors
    });

    // -- Credentials ----------------------------------------------------------

    api.validateCredential = function (value) {
        return helpers.validateTokenFormat(value);
    };

    // -- Inbox fetch ----------------------------------------------------------

    // Build the paginated inbox fetch; the script reads the token line from stdin and prints the pages.
    api.buildInboxFetchRequest = function (token, pageLimit) {
        var policy = retryPolicy();
        return {
            command: [
                constants.shellInterpreter,
                scripts.fetchInbox,
                constants.fetchSplitToken,
                String(properties.messagesPerPage),
                String(pageLimit),
                String(constants.connectTimeoutSeconds),
                String(constants.maxTimeSeconds),
                constants.acceptHeader,
                properties.apiVersion,
                buildInboxUrl(),
                String(policy.http2RetryCount),
                String(policy.http2RetryDelayBaseSeconds),
                String(policy.retryCount),
                String(policy.maximumRetryTimeSeconds)
            ],
            stdin: String(token || "") + "\n"
        };
    };
    // Read how many pages the fetch script reports, and how many calls they amount to.
    api.readFetchSummary = function (stderrLines) {
        var pageCount = readMarker(stderrLines, "__GH_FETCH_PAGES=");
        var participatingPageCount = readMarker(stderrLines, "__GH_FETCH_PARTICIPATING_PAGES=");
        var retryCount = readMarker(stderrLines, "__GH_FETCH_RETRIES=");
        return {
            pageCount: pageCount,
            participatingPageCount: participatingPageCount,
            retryCount: retryCount,
            callCount: pageCount > 0 ? pageCount + participatingPageCount + retryCount : 0
        };
    };
    // Translate curl stderr into a user-facing network, authentication or API error.
    api.describeFetchFailure = function (stderrText) {
        var lower = String(stderrText || "").toLowerCase();
        if (lower.indexOf("could not resolve host") >= 0) return "Connection error: could not resolve api.github.com.";
        if (lower.indexOf("failed to connect") >= 0 || lower.indexOf("connection refused") >= 0)
            return "Connection error: failed to connect to GitHub.";
        if (lower.indexOf("timed out") >= 0 || lower.indexOf("operation timed out") >= 0)
            return "Connection error: GitHub request timed out.";
        if (lower.indexOf("ssl") >= 0 || lower.indexOf("certificate") >= 0)
            return "Connection error: TLS/SSL failure while contacting GitHub.";
        if (lower.indexOf("401") >= 0 || lower.indexOf("bad credentials") >= 0)
            return "Authentication error: GitHub token was rejected.";
        if (lower.indexOf("403") >= 0 || lower.indexOf("rate limit") >= 0)
            return "GitHub API error: request was forbidden or rate limited.";
        return "GitHub request failed. Check token or network.";
    };
    // Build the parser message for the fetched pages, which the provider's parser worker understands.
    api.buildInboxParseRequest = function (seq, chunks, summary) {
        return {
            seq: seq,
            payloadText: (chunks || []).join("\n") + "\n",
            separator: constants.fetchSplitToken,
            allSegmentCount: summary.pageCount,
            participatingSegmentCount: summary.participatingPageCount,
            chunkSize: constants.messagesParseChunkSize
        };
    };

    // -- Mutations ------------------------------------------------------------

    // Build the request for one thread action: read or done. Returns null for an unknown action or id.
    // GitHub has no unread request: PATCH on a thread only marks it read, so no unread action is offered.
    api.buildThreadActionRequest = function (token, action, threadId) {
        var thread = String(threadId || "");
        if (!/^\d+$/.test(thread)) return null;
        var url = properties.apiBaseUrl + properties.threadPath + "/" + thread;

        if (action === "read") return mutationRequest(token, "PATCH", url, "");
        if (action === "done") return mutationRequest(token, "DELETE", url, "");
        return null;
    };
    // Build the request that marks one repository's notifications as read; null when the name is unsafe.
    api.buildContainerReadRequest = function (token, containerName) {
        var url = buildRepositoryApiUrl(containerName, "notifications");
        if (!url) return null;
        return mutationRequest(token, "PUT", url, "");
    };
    api.buildMarkAllReadRequest = function (token) {
        return mutationRequest(token, "PUT", buildInboxUrl(), "");
    };
    // Read the HTTP status that a mutation printed, and report success or a short failure message.
    api.readMutationResult = function (stdoutText) {
        var statusCode = parseInt(String(stdoutText || "").trim());
        var success =
            !isNaN(statusCode) &&
            statusCode >= constants.successStatusMin &&
            statusCode < constants.successStatusExclusiveMax;
        return {
            success: success,
            errorMessage: success ? "" : "Action failed (HTTP " + (isNaN(statusCode) ? "?" : statusCode) + ")."
        };
    };

    // -- Participants ---------------------------------------------------------

    // Expand participant details with the automatic prefetch script, which filters the JSON with jq.
    api.buildAuthorExpansionRequest = function (token, urls) {
        var policy = retryPolicy();
        return {
            command: [
                "nice",
                "-n",
                String(constants.authorCommandPriority),
                constants.shellInterpreter,
                scripts.extractAuthors,
                constants.authorSplitToken,
                String(constants.connectTimeoutSeconds),
                String(constants.maxTimeSeconds),
                constants.acceptHeader,
                properties.apiVersion,
                String(policy.retryCount),
                String(policy.maximumRetryTimeSeconds),
                scripts.extractAuthorsFilter
            ].concat(nonBlank(urls)),
            stdin: String(token || "") + "\n"
        };
    };
    // Fetch raw participant responses for a user-driven request.
    api.buildAuthorFetchRequest = function (token, urls) {
        var policy = retryPolicy();
        return {
            command: [
                constants.shellInterpreter,
                scripts.fetchAuthors,
                constants.authorSplitToken,
                String(constants.connectTimeoutSeconds),
                String(constants.maxTimeSeconds),
                constants.acceptHeader,
                properties.apiVersion,
                String(policy.retryCount),
                String(policy.maximumRetryTimeSeconds)
            ].concat(nonBlank(urls)),
            stdin: String(token || "") + "\n"
        };
    };
    // Build the parser message for one author response, including whether its replies may point to a parent subject.
    api.buildAuthorParseRequest = function (request, buffer) {
        return {
            action: "parseAuthors",
            generation: request.generation,
            threadId: request.threadId || "",
            updatedAt: request.updatedAt || "",
            requestedUrls: request.requestedUrls || [],
            automaticPrefetch: !!request.automaticPrefetch,
            subjectType: request.subjectType || "",
            reason: request.reason || "",
            shouldExpand:
                !request.automaticPrefetch && subjectRules.shouldExpandFromRequestedUrls(request.requestedUrls || []),
            fallbackAuthor: request.fallbackAuthor || null,
            subjectTitle: request.subjectTitle || "",
            buffer: buffer,
            splitToken: constants.authorSplitToken
        };
    };

    // -- Avatars --------------------------------------------------------------

    // Build the public avatar download; the host retries it within the returned policy.
    api.buildAvatarDownloadRequest = function (remoteUrl, localPath) {
        var policy = retryPolicy();
        return {
            command: [
                "dms",
                "dl",
                "--connect-timeout",
                String(constants.avatarDownloadConnectTimeoutSeconds),
                "--timeout",
                String(constants.avatarDownloadMaxTimeSeconds),
                "-o",
                localPath,
                "--",
                remoteUrl
            ],
            maximumRetries: policy.retryCount,
            retryWindowMs: policy.maximumRetryTimeSeconds * constants.millisecondsPerSecond,
            retryDelayMs: constants.avatarDownloadRetryDelayMs
        };
    };
    api.buildAccountAvatarUrl = function (login) {
        if (!helpers.isSafeGitHubLogin(login)) return "";
        return (
            properties.avatarsBaseUrl +
            "/" +
            encodeURIComponent(String(login).trim()) +
            "?size=" +
            properties.avatarSizePx
        );
    };
    // Build the avatar of a GitHub App, used by bot participants.
    api.buildApplicationAvatarUrl = function (slug) {
        var normalizedSlug = String(slug || "").trim();
        if (!/^[A-Za-z\d][A-Za-z\d._-]*$/.test(normalizedSlug)) return "";
        return (
            properties.webBaseUrl +
            "/apps/" +
            encodeURIComponent(normalizedSlug) +
            ".png?size=" +
            properties.avatarSizePx
        );
    };
    api.buildAccountWebUrl = function (login) {
        if (!helpers.isSafeGitHubLogin(login)) return "";
        return properties.webBaseUrl + "/" + encodeURIComponent(String(login).trim());
    };
    api.buildContainerWebUrl = function (containerName) {
        var parts = String(containerName || "").split("/");
        if (
            parts.length !== 2 ||
            !/^[A-Za-z\d_.-]+$/.test(parts[0]) ||
            !/^[A-Za-z\d_.-]+$/.test(parts[1]) ||
            parts[0] === "." ||
            parts[0] === ".." ||
            parts[1] === "." ||
            parts[1] === ".."
        )
            return "";
        return properties.webBaseUrl + "/" + encodeURIComponent(parts[0]) + "/" + encodeURIComponent(parts[1]);
    };
    api.buildRepositoryApiUrl = buildRepositoryApiUrl;

    // -- Validation -----------------------------------------------------------

    api.isSafeLogin = function (value) {
        return helpers.isSafeGitHubLogin(value);
    };
    api.isAllowedAvatarUrl = function (url) {
        return helpers.isAllowedAvatarUrl(url);
    };
    api.isAllowedApiUrl = function (url) {
        return helpers.isSafeGitHubApiUrl(url);
    };
    api.isAllowedWebUrl = function (url) {
        return helpers.isSafeGitHubWebUrl(url);
    };

    // -- Display --------------------------------------------------------------

    api.reasonLabel = function (reason) {
        return helpers.reasonLabel(reason);
    };
    api.subjectIconName = function (subjectType) {
        return helpers.subjectIconName(subjectType);
    };
    api.subjectDisplayLabel = function (subjectType) {
        return helpers.subjectDisplayLabel(subjectType);
    };
    api.subjectReferenceLabel = function (subjectType, subjectApiUrl, webUrl, explicitReference) {
        return helpers.subjectReferenceLabel(subjectType, subjectApiUrl, webUrl, explicitReference);
    };

    // -- Subject policy -------------------------------------------------------

    api.isCiSubjectType = subjectRules.isCiSubjectType;
    api.filterAuthorsForSubject = subjectRules.filterAuthorsForSubject;
    api.normalizeAuthorsForSubject = subjectRules.normalizeAuthorsForSubject;
    api.requiresSubjectReferenceResolution = subjectRules.requiresSubjectReferenceResolution;
    api.requiresSubjectWebUrlResolution = subjectRules.requiresSubjectWebUrlResolution;
    api.shouldFetchAuthorDetailsForMessage = subjectRules.shouldFetchAuthorDetailsForMessage;
    api.shouldExpandFromRequestedUrls = subjectRules.shouldExpandFromRequestedUrls;
    api.authorFetchedAtValue = subjectRules.authorFetchedAtValue;
    api.fetchedAtMatches = subjectRules.fetchedAtMatches;
    api.repositoryWebUrlForMessage = subjectRules.repositoryWebUrlForMessage;
    api.isNotificationThreadWebUrl = function (url) {
        return String(url || "").indexOf(properties.webBaseUrl + "/notifications/threads/") === 0;
    };

    return api;
}
