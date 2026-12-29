// GitHubSubjectRules.js - GitHub policy for which participants to keep, which endpoints to request and when to resolve links.
// Receives the provider's author tools and declared values; it never touches QML, storage or other providers.

.pragma library
.import "./Contracts/GitHubSubjectType.js" as GitHubSubjectType

// Prefix that marks an author fetch with the author-cache policy version, so older markers never match.
const AUTHOR_FETCH_MARKER_PREFIX = "authors-v4:";

// Build the subject policy from the author tools and the declared web base and display limit.
function create(authorTools, options) {
    // Recognize check-suite, check-run and workflow-run subjects case-insensitively.
    function isCiSubjectType(subjectType) {
        var normalizedType = String(subjectType || "").toLowerCase();
        return (
            normalizedType === GitHubSubjectType.CheckSuite ||
            normalizedType === GitHubSubjectType.CheckRun ||
            normalizedType === GitHubSubjectType.WorkflowRun
        );
    }

    // Exclude GitHub Actions automation from issue and pull-request participant lists.
    function filterAuthorsForSubject(normalizedType, authors) {
        var source = authors || [];
        if (normalizedType !== GitHubSubjectType.PullRequest && normalizedType !== GitHubSubjectType.Issue)
            return source;

        var filtered = [];
        for (var index = 0; index < source.length; index++) {
            var author = source[index] || {};
            var login = String(author.login || "")
                .trim()
                .toLowerCase();
            var htmlUrl = String(author.htmlUrl || author.html_url || "")
                .trim()
                .toLowerCase();
            if (
                login === "github-actions" ||
                login === "github-actions[bot]" ||
                htmlUrl === options.webBaseUrl + "/apps/github-actions"
            )
                continue;
            filtered.push(author);
        }
        return filtered;
    }

    // Filter automation, keep one CI actor and cap comment or pull-request author lists at the display limit.
    function normalizeAuthorsForSubject(subjectType, reason, authors) {
        var source = authors || [];
        var normalizedType = String(subjectType || "").toLowerCase();
        var normalizedReason = String(reason || "").toLowerCase();
        var filtered = filterAuthorsForSubject(normalizedType, source);

        if (isCiSubjectType(subjectType) && filtered.length > 1) return filtered.slice(0, 1);

        if (
            (normalizedType === GitHubSubjectType.PullRequest || normalizedType === GitHubSubjectType.Issue) &&
            normalizedReason === "comment" &&
            filtered.length > options.maxAuthorsDisplayedPerMessage
        )
            return filtered.slice(0, options.maxAuthorsDisplayedPerMessage);

        if (
            normalizedType === GitHubSubjectType.PullRequest &&
            normalizedReason === "author" &&
            filtered.length > options.maxAuthorsDisplayedPerMessage
        )
            return filtered.slice(0, options.maxAuthorsDisplayedPerMessage);

        return filtered;
    }

    // Use the message's repository URL, falling back to a URL built from its repository name.
    function repositoryWebUrlForMessage(item) {
        var repositoryUrl = String((item && item.repositoryUrl) || "").trim();
        if (repositoryUrl) return repositoryUrl;

        var repository = String((item && item.repository) || "").trim();
        return repository ? options.webBaseUrl + "/" + repository : "";
    }

    // Fetch workflow details when a CI subject has no displayable run number.
    function requiresSubjectReferenceResolution(item) {
        if (!item) return false;
        if (!isCiSubjectType(item.subjectType)) return false;
        return String(item.subjectReference || "").trim() === "";
    }

    // Resolve generic CI links and release links that have not yet been confirmed by the API.
    function requiresSubjectWebUrlResolution(item) {
        if (!item) return false;

        var subjectType = String(item.subjectType || "").toLowerCase();
        var reason = String(item.reason || "").toLowerCase();
        var rawUrl = String(item.webUrl || "").trim();
        var repositoryUrl = repositoryWebUrlForMessage(item);
        var subjectApiUrl = String(item.subjectApiUrl || "").trim();

        if (reason === "ci_activity" || isCiSubjectType(subjectType)) {
            return (
                !rawUrl ||
                rawUrl === repositoryUrl ||
                rawUrl === repositoryUrl + "/actions" ||
                rawUrl.indexOf(options.webBaseUrl + "/notifications/threads/") === 0
            );
        }

        if (subjectType === GitHubSubjectType.Release && /\/releases\/\d+$/.test(subjectApiUrl)) {
            if (!rawUrl || rawUrl === repositoryUrl || rawUrl === repositoryUrl + "/releases") return true;

            // Older cache entries guessed the tag from the notification title.
            // Numeric release API subjects need one enrichment fetch to get the
            // authoritative html_url, including suffixes like -rc15.
            if (rawUrl.indexOf("/releases/tag/") >= 0 && !item.webUrlResolved) return true;
        }

        return false;
    }

    // Expand comment or detail responses that may refer back to a parent issue or pull request.
    function shouldExpandFromRequestedUrls(urls) {
        if (!urls || urls.length === 0) return false;

        for (var index = 0; index < urls.length; index++) {
            var normalized = authorTools.normalizeApiUrl(urls[index]);
            if (!normalized) continue;
            if (!authorTools.isThreadParentApiUrl(normalized)) return true;
        }

        return false;
    }

    // Request participant detail endpoints only for issue or pull-request root subjects.
    function shouldFetchAuthorDetailsForMessage(item) {
        if (!item) return false;

        var subjectApiUrl = authorTools.resolveSubjectApiUrlForAuthors(item);
        if (!subjectApiUrl) return false;

        return authorTools.isThreadParentApiUrl(subjectApiUrl);
    }

    // Prefix nonempty activity timestamps with the author-cache policy version; missing time stays empty.
    function authorFetchedAtValue(updatedAt) {
        var value = String(updatedAt || "");
        return value ? AUTHOR_FETCH_MARKER_PREFIX + value : "";
    }

    // Compare saved fetch markers with the notification activity being resolved.
    function fetchedAtMatches(cachedValue, updatedAt) {
        return String(cachedValue || "") === authorFetchedAtValue(updatedAt);
    }

    return {
        authorFetchedAtValue: authorFetchedAtValue,
        fetchedAtMatches: fetchedAtMatches,
        filterAuthorsForSubject: filterAuthorsForSubject,
        isCiSubjectType: isCiSubjectType,
        normalizeAuthorsForSubject: normalizeAuthorsForSubject,
        repositoryWebUrlForMessage: repositoryWebUrlForMessage,
        requiresSubjectReferenceResolution: requiresSubjectReferenceResolution,
        requiresSubjectWebUrlResolution: requiresSubjectWebUrlResolution,
        shouldExpandFromRequestedUrls: shouldExpandFromRequestedUrls,
        shouldFetchAuthorDetailsForMessage: shouldFetchAuthorDetailsForMessage
    };
}
