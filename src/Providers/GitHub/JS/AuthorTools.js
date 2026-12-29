// AuthorTools.js - pure participant normalization and bounded GitHub author endpoint planning.
// Receives a JavaScript facade and plain declarations; never accesses QML or shared state.

.import "./AuthorParser.js" as AuthorParser
.import "./GitHubSyntaxRules.js" as SyntaxRules
.import "./Contracts/GitHubApiResource.js" as GitHubApiResource
.import "./Contracts/GitHubSubjectType.js" as GitHubSubjectType

.pragma library

// A subject path has owner, repository, section and id segments; an action run path adds the run id after "runs".
const MINIMUM_SUBJECT_PATH_SEGMENTS = 4;
const SUBJECT_ID_SEGMENT_INDEX = 3;
const ACTION_RUN_PATH_SEGMENTS = 5;
const ACTION_RUN_ID_SEGMENT_INDEX = 4;
// Query that limits the recent workflow runs requested for CI subjects.
const RECENT_RUNS_PAGE_QUERY = "per_page=5";

// Construct stateless author operations using validated provider declarations.
function create(providerApi, properties, perPageQuery) {
    // One parser serves the worker and this planner; avatar URLs come from the provider facade here.
    var parser = AuthorParser.createAuthorParser(
        {
            accountAvatarUrl: function (login) {
                return providerApi ? providerApi.buildAccountAvatarUrl(login) : "";
            },
            appAvatarUrl: function (htmlUrl, slug) {
                return providerApi ? providerApi.buildApplicationAvatarUrl(slug) : "";
            }
        },
        SyntaxRules
    );
    var appSlugFromHtmlUrl = parser.appSlugFromHtmlUrl;
    var authorAvatarUrl = parser.authorAvatarUrl;
    var authorKey = parser.authorKey;
    var collectSubjectExpansionUrls = parser.collectSubjectExpansionUrls;
    var defaultAvatarUrlForLogin = parser.defaultAvatarUrlForLogin;
    var isGitHubAppUrl = parser.isGitHubAppUrl;
    var isLikelyGitHubLogin = parser.isLikelyGitHubLogin;
    var isLikelyGitHubUserObject = parser.isLikelyGitHubUserObject;
    var isPreExtractedAuthorPayload = parser.isPreExtractedAuthorPayload;
    var isThreadParentApiUrl = parser.isThreadParentSubjectApiUrl;
    var parseSubjectAuthors = parser.parseSubjectAuthors;
    var parseSubjectAuthorsMulti = parser.parseSubjectAuthorsMulti;
    var parseSubjectExpansionUrls = parser.parseSubjectExpansionUrls;
    var pushAuthorCandidate = parser.pushAuthorCandidate;

    // Planning accepts only the strict subject rules, and only URLs the provider facade allows.
    function normalizeApiUrl(url) {
        let normalized = parser.normalizeSubjectApiUrl(url);
        if (!providerApi || !normalized || !providerApi.isAllowedApiUrl(normalized)) return "";
        return normalized;
    }
    // Convert recognized GitHub subject links into validated API endpoints.
    function apiUrlFromWebUrl(webUrl) {
        let normalized = String(webUrl || "").trim();

        if (!providerApi || !normalized || normalized.indexOf(properties.webBaseUrl + "/") !== 0) return "";

        let pathOnly = normalized.split("#")[0].split("?")[0];
        let path = pathOnly.substring((properties.webBaseUrl + "/").length);
        let parts = path.split("/");
        if (parts.length < MINIMUM_SUBJECT_PATH_SEGMENTS) return "";

        let owner = parts[0];
        let repository = parts[1];
        let section = parts[2];
        let subjectId = parts[SUBJECT_ID_SEGMENT_INDEX];
        if (!owner || !repository || !section || !subjectId) return "";

        if (section === "pull") section = GitHubApiResource.Pulls;

        if (section === "issues" || section === GitHubApiResource.Pulls || section === "discussions") {
            if (!/^\d+$/.test(subjectId)) return "";
            return providerApi.buildRepositoryApiUrl(owner + "/" + repository, section + "/" + subjectId);
        }

        if (section === "commit")
            return providerApi.buildRepositoryApiUrl(owner + "/" + repository, "commits/" + subjectId);

        if (section === "actions" && subjectId === "runs" && parts.length >= ACTION_RUN_PATH_SEGMENTS) {
            let runId = parts[ACTION_RUN_ID_SEGMENT_INDEX];
            if (!/^\d+$/.test(runId)) return "";
            return providerApi.buildRepositoryApiUrl(owner + "/" + repository, "actions/runs/" + runId);
        }

        return "";
    }
    // Append query options without dropping an endpoint's existing query string.
    function appendAuthorQuery(url, query) {
        if (!url) return "";
        return url + (url.indexOf("?") >= 0 ? "&" : "?") + query;
    }

    // =========================================================================
    //  Author Fetch URL Building
    // =========================================================================

    // Plan subject and optional timeline endpoints without duplicate requests.
    function buildAuthorFetchUrls(subjectApiUrl, subjectType, includeDetails, reason) {
        let urls = [];

        // Add each planned endpoint once; the caller applies the request-count cap.
        function push(url) {
            if (!url || urls.indexOf(url) >= 0) return;
            urls.push(url);
        }

        let threadParentUrl = isThreadParentApiUrl(subjectApiUrl);
        push(subjectApiUrl);

        if (includeDetails === false) return urls;

        if (threadParentUrl) {
            let isPullRequest = subjectApiUrl.indexOf("/pulls/") >= 0;
            let issueApiUrl = isPullRequest ? subjectApiUrl.replace("/pulls/", "/issues/") : subjectApiUrl;

            push(appendAuthorQuery(issueApiUrl + "/timeline", perPageQuery));
        }

        if (subjectApiUrl.indexOf("/discussions/") >= 0)
            push(appendAuthorQuery(subjectApiUrl + "/comments", perPageQuery));

        if (subjectApiUrl.indexOf("/commits/") >= 0) push(appendAuthorQuery(subjectApiUrl + "/comments", perPageQuery));

        if (subjectApiUrl.indexOf("/check-suites/") >= 0) {
            push(appendAuthorQuery(subjectApiUrl + "/check-runs", perPageQuery));
            let checkSuiteRepoRunsUrl = repoActionsRunsUrlFromSubjectApiUrl(subjectApiUrl);
            if (checkSuiteRepoRunsUrl) push(appendAuthorQuery(checkSuiteRepoRunsUrl, RECENT_RUNS_PAGE_QUERY));
        }

        if (subjectApiUrl.indexOf("/actions/runs") >= 0 && subjectApiUrl.indexOf("/actions/runs/") < 0)
            push(appendAuthorQuery(subjectApiUrl, RECENT_RUNS_PAGE_QUERY));

        if (subjectApiUrl.indexOf("/actions/runs/") >= 0)
            push(appendAuthorQuery(subjectApiUrl + "/jobs", perPageQuery));

        return urls;
    }
    // Build the repository workflow endpoint only for recognized CI subject types.
    function buildCiApiUrl(repoFullName, subjectType) {
        if (!repoFullName) return "";
        let normalizedType = String(subjectType || "").toLowerCase();
        if (normalizedType !== GitHubSubjectType.CheckSuite && normalizedType !== GitHubSubjectType.WorkflowRun)
            return "";

        return providerApi ? providerApi.buildRepositoryApiUrl(repoFullName, "actions/runs") : "";
    }

    // =========================================================================
    //  Subject Expansion URL Parsing
    // =========================================================================

    // =========================================================================
    //  Author Validation & Key Building
    // =========================================================================

    // Merge existing and incoming participants in order, keeping each account once.
    function mergeAuthorLists(existingAuthors, incomingAuthors) {
        let merged = [];
        let byKey = {};

        let existing = existingAuthors || [];
        for (let existingIndex = 0; existingIndex < existing.length; existingIndex++)
            pushAuthorCandidate(merged, byKey, existing[existingIndex]);

        let incoming = incomingAuthors || [];
        for (let incomingIndex = 0; incomingIndex < incoming.length; incomingIndex++)
            pushAuthorCandidate(merged, byKey, incoming[incomingIndex]);

        return merged;
    }

    // =========================================================================
    //  URL Normalization
    // =========================================================================

    // =========================================================================
    //  Author Parsing from API Responses
    // =========================================================================

    // =========================================================================
    //  Author List Operations
    // =========================================================================

    // Derive the repository workflow endpoint from a validated check-suite subject.
    function repoActionsRunsUrlFromSubjectApiUrl(subjectApiUrl) {
        let normalized = normalizeApiUrl(subjectApiUrl);
        if (!normalized) return "";

        if (!providerApi) return "";
        let prefix = properties.apiBaseUrl + "/repos/";
        let path = normalized.substring(prefix.length);
        let parts = path.split("/");
        if (parts.length < MINIMUM_SUBJECT_PATH_SEGMENTS || parts[2] !== "check-suites") return "";

        return providerApi.buildRepositoryApiUrl(parts[0] + "/" + parts[1], "actions/runs");
    }
    // Prefer a validated subject endpoint, then its web link, then a CI fallback.
    function resolveSubjectApiUrlForAuthors(item) {
        if (!item) return "";

        let directUrl = normalizeApiUrl(item.subjectApiUrl || "");
        if (directUrl) return directUrl;

        let fromWeb = normalizeApiUrl(apiUrlFromWebUrl(item.webUrl || ""));
        if (fromWeb) return fromWeb;

        return buildCiApiUrl(item.repository || "", item.subjectType || "");
    }

    return {
        apiUrlFromWebUrl: apiUrlFromWebUrl,
        appSlugFromHtmlUrl: appSlugFromHtmlUrl,
        appendAuthorQuery: appendAuthorQuery,
        authorAvatarUrl: authorAvatarUrl,
        authorKey: authorKey,
        buildAuthorFetchUrls: buildAuthorFetchUrls,
        buildCiApiUrl: buildCiApiUrl,
        collectSubjectExpansionUrls: collectSubjectExpansionUrls,
        defaultAvatarUrlForLogin: defaultAvatarUrlForLogin,
        isGitHubAppUrl: isGitHubAppUrl,
        isLikelyGitHubLogin: isLikelyGitHubLogin,
        isLikelyGitHubUserObject: isLikelyGitHubUserObject,
        isPreExtractedAuthorPayload: isPreExtractedAuthorPayload,
        isThreadParentApiUrl: isThreadParentApiUrl,
        mergeAuthorLists: mergeAuthorLists,
        normalizeApiUrl: normalizeApiUrl,
        parseSubjectAuthors: parseSubjectAuthors,
        parseSubjectAuthorsMulti: parseSubjectAuthorsMulti,
        parseSubjectExpansionUrls: parseSubjectExpansionUrls,
        pushAuthorCandidate: pushAuthorCandidate,
        repoActionsRunsUrlFromSubjectApiUrl: repoActionsRunsUrlFromSubjectApiUrl,
        resolveSubjectApiUrlForAuthors: resolveSubjectApiUrlForAuthors
    };
}
