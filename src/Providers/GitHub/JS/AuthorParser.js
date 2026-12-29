// AuthorParser.js - parses GitHub author, expansion and subject data from response payloads.
// Both the inbox worker and AuthorTools use this one rule set; callers inject their avatar URL builders and the syntax rules.
// Its constants are declared here, not imported, because the worker includes this file with Qt.include.

// Score weights for choosing the workflow run that matches a notification; the highest score wins.
// An explicit run URL from the response always wins, so its score is larger than any computed run score.
var EXPLICIT_ACTION_RUN_URL_SCORE = 1000000;
var RUN_NAME_MATCH_SCORE = 100;
var RUN_DISPLAY_TITLE_MATCH_SCORE = 40;
var RUN_NAME_MISMATCH_PENALTY = 100;
var RUN_BRANCH_MATCH_SCORE = 100;
var RUN_BRANCH_MISMATCH_PENALTY = 100;
var RUN_CONCLUSION_MATCH_SCORE = 50;
var RUN_CONCLUSION_MISMATCH_PENALTY = 40;
var RUN_CLOSE_TIME_SCORE = 40;
var RUN_CLOSE_TIME_WINDOW_MINUTES = 10;
var RUN_NEAR_TIME_SCORE = 20;
var RUN_NEAR_TIME_WINDOW_MINUTES = 120;
var RUN_FAR_TIME_MAXIMUM_PENALTY = 40;
var MILLISECONDS_PER_MINUTE = 60000;
var MINUTES_PER_HOUR = 60;
// The deepest level of nested objects that author discovery reads, so large responses cannot monopolize the worker.
var MAXIMUM_AUTHOR_WALK_DEPTH = 4;
// A thread-parent API URL has the form https://api.github.com/repos/<owner>/<repo>/<kind>/<number>, split on "/".
var THREAD_PARENT_PATH_SEGMENT_COUNT = 8;
var REPOS_PATH_SEGMENT_INDEX = 3;
var THREAD_KIND_PATH_SEGMENT_INDEX = 6;
var THREAD_NUMBER_PATH_SEGMENT_INDEX = 7;

// Build the author parser, using the avatar builders and the GitHub syntax rules of the calling context.
function createAuthorParser(avatarBuilders, syntaxRules) {
    // Build the fallback avatar-host URL for a nonempty account name.
    function defaultAvatarUrlForLogin(login) {
        var normalized = String(login || "").trim();
        if (!normalized) return "";
        return avatarBuilders.accountAvatarUrl(normalized);
    }

    // Prefer an explicit avatar URL, then an app icon, then the account avatar endpoint.
    function authorAvatarUrl(authorLike) {
        if (!authorLike) return "";
        var avatarUrl = String(authorLike.avatarUrl || authorLike.avatar_url || "").trim();
        if (avatarUrl) return avatarUrl;
        var htmlUrl = String(authorLike.htmlUrl || authorLike.html_url || "").trim();
        if (isGitHubAppUrl(htmlUrl)) return avatarBuilders.appAvatarUrl(htmlUrl, appSlugFromHtmlUrl(htmlUrl));
        var login = String(authorLike.login || "").trim();
        if (login) return defaultAvatarUrlForLogin(login);
        return "";
    }

    // Extract the first path segment after GitHub's app-profile prefix.
    function appSlugFromHtmlUrl(htmlUrl) {
        var normalized = String(htmlUrl || "").trim();
        var prefix = "https://github.com/apps/";
        if (normalized.indexOf(prefix) !== 0) return "";
        var slug = normalized.substring(prefix.length).split(/[/?#]/)[0];
        return String(slug || "").trim();
    }

    // Recognize app-profile URLs with a nonempty slug.
    function isGitHubAppUrl(htmlUrl) {
        return appSlugFromHtmlUrl(htmlUrl) !== "";
    }

    // Deduplicate by case-insensitive login, falling back to profile or avatar URL.
    function authorKey(login, htmlUrl, avatarUrl) {
        var normalizedLogin = String(login || "")
            .trim()
            .toLowerCase();
        if (normalizedLogin) return normalizedLogin;
        var normalizedHtml = String(htmlUrl || "").trim();
        if (normalizedHtml) return normalizedHtml;
        return String(avatarUrl || "").trim();
    }

    // Identify account-like actors from their type or profile, excluding explicit organizations.
    function isLikelyGitHubUserObject(userLike, login, avatarUrl, htmlUrl) {
        if (!userLike || typeof userLike !== "object") return false;
        var normalizedLogin = String(login || "").trim();
        if (!syntaxRules.isSafeGitHubLogin(normalizedLogin)) return false;
        var normalizedType = String(userLike.type || "")
            .trim()
            .toLowerCase();
        if (
            normalizedType === "user" ||
            normalizedType === "bot" ||
            normalizedType === "app" ||
            normalizedType === "mannequin"
        )
            return true;
        if (normalizedType === "organization") return false;
        var normalizedAvatar = String(avatarUrl || "")
            .trim()
            .toLowerCase();
        if (normalizedAvatar.indexOf("https://avatars.githubusercontent.com/") === 0) return true;
        if (normalizedAvatar.indexOf("https://github.com/") === 0 && normalizedAvatar.indexOf(".png") > 0) return true;
        var normalizedHtml = String(htmlUrl || "")
            .trim()
            .toLowerCase();
        var lowerLogin = normalizedLogin.toLowerCase();
        if (appSlugFromHtmlUrl(normalizedHtml) === lowerLogin) return true;
        if (normalizedHtml === "https://github.com/" + lowerLogin) return true;
        if (normalizedHtml.indexOf("https://github.com/" + lowerLogin + "/") === 0) return true;
        return false;
    }

    // Normalize an actor and fill missing fields on an existing matching author.
    function pushAuthorCandidate(target, byKey, userLike) {
        if (!userLike || typeof userLike !== "object") return;
        var htmlUrl = userLike.html_url || userLike.htmlUrl || "";
        var login = String(userLike.login || userLike.slug || appSlugFromHtmlUrl(htmlUrl) || "").trim();
        var avatarUrl = userLike.avatar_url || userLike.avatarUrl || "";
        if (!isLikelyGitHubUserObject(userLike, login, avatarUrl, htmlUrl)) return;
        htmlUrl = String(htmlUrl || "").trim();
        if (!htmlUrl && String(userLike.slug || "").trim())
            htmlUrl = "https://github.com/apps/" + encodeURIComponent(String(userLike.slug).trim());
        if (!htmlUrl) htmlUrl = "https://github.com/" + encodeURIComponent(login);
        avatarUrl = authorAvatarUrl({ login: login, avatarUrl: avatarUrl, htmlUrl: htmlUrl });
        var key = authorKey(login, htmlUrl, avatarUrl);
        if (!key) return;
        if (byKey.hasOwnProperty(key)) {
            var existing = target[byKey[key]];
            if (!existing.login && login) existing.login = login;
            if (!existing.avatarUrl && avatarUrl) existing.avatarUrl = avatarUrl;
            if (!existing.htmlUrl && htmlUrl) existing.htmlUrl = htmlUrl;
            return;
        }
        byKey[key] = target.length;
        target.push({ login: login, avatarUrl: avatarUrl, htmlUrl: htmlUrl });
    }

    // Parse one JSON page, or return null when the page is malformed.
    function parseOptionalPage(pageText) {
        try {
            return { value: JSON.parse(pageText) };
        } catch (error) {
            // documented exception: optional detail pages may be malformed, and one bad page must not discard the inbox item or the other pages.
            return null;
        }
    }

    // Split a delimiter-separated payload into its non-empty pages and parse each page that is well formed.
    function parsedPages(payloadText, splitToken) {
        var marker = "\n" + (splitToken || "") + "\n";
        var normalized = String(payloadText || "");
        if (normalized.length > 0 && normalized.charAt(normalized.length - 1) !== "\n") normalized += "\n";
        var parts = normalized.split(marker);
        var pages = [];
        for (var index = 0; index < parts.length; index++) {
            var part = String(parts[index] || "").trim();
            if (!part) continue;
            var page = parseOptionalPage(part);
            if (page) pages.push(page.value);
        }
        return pages;
    }

    // Extract the authors of one parsed response page, bounding nested traversal.
    function authorsFromPage(parsed) {
        var authors = [];
        var byKey = {};

        if (isPreExtractedAuthorPayload(parsed)) {
            for (var extractedIndex = 0; extractedIndex < parsed.authors.length; extractedIndex++)
                pushAuthorCandidate(authors, byKey, parsed.authors[extractedIndex]);
            return authors;
        }

        // Accept either a candidate object or a list without losing individual authors.
        function pushAuthorValue(value) {
            if (!value) return;
            if (Array.isArray(value)) {
                for (var i = 0; i < value.length; i++) pushAuthorValue(value[i]);
                return;
            }
            pushAuthorCandidate(authors, byKey, value);
        }

        // Read only recognized actor fields instead of treating every nested user as an author.
        function collectFromNode(value) {
            if (!value || typeof value !== "object") return;
            pushAuthorValue(value.actor);
            pushAuthorValue(value.triggering_actor);

            pushAuthorValue(value.user);
            pushAuthorValue(value.author);
            pushAuthorValue(value.sender);
            pushAuthorValue(value.creator);
            pushAuthorValue(value.merged_by);
            pushAuthorValue(value.closed_by);
            pushAuthorValue(value.dismissed_by);
        }

        // Bound recursive author discovery so deeply nested responses cannot monopolize the worker.
        function walk(value, depth) {
            if (!value || depth > MAXIMUM_AUTHOR_WALK_DEPTH) return;
            if (Array.isArray(value)) {
                for (var i = value.length - 1; i >= 0; i--) walk(value[i], depth + 1);
                return;
            }
            if (typeof value !== "object") return;
            collectFromNode(value);
            for (var propertyName in value) {
                if (!value.hasOwnProperty(propertyName)) continue;
                if (
                    propertyName === "owner" ||
                    propertyName === "repository" ||
                    propertyName === "repo" ||
                    propertyName === "head_repository" ||
                    propertyName === "base_repository" ||
                    propertyName === "head_repo" ||
                    propertyName === "base_repo"
                )
                    continue;
                var child = value[propertyName];
                if (!child || typeof child !== "object") continue;
                walk(child, depth + 1);
            }
        }
        walk(parsed, 0);
        return authors;
    }

    // Extract authors from known actor fields or a pre-extracted payload, skipping a malformed payload.
    function parseSubjectAuthors(payloadText) {
        var page = parseOptionalPage(payloadText || "{}");
        return page ? authorsFromPage(page.value) : [];
    }

    // Recognize the jq envelope containing authors and extracted subject or workflow details.
    function isPreExtractedAuthorPayload(value) {
        return (
            value &&
            typeof value === "object" &&
            !Array.isArray(value) &&
            Array.isArray(value.authors) &&
            (value.hasOwnProperty("subjectWebUrl") ||
                value.hasOwnProperty("actionRuns") ||
                value.hasOwnProperty("release"))
        );
    }

    // Merge distinct authors from delimiter-separated subject-detail responses.
    function parseSubjectAuthorsMulti(payloadText, splitToken) {
        var merged = [];
        var mergedByKey = {};
        var pages = parsedPages(payloadText, splitToken);
        for (var pageIndex = 0; pageIndex < pages.length; pageIndex++) {
            var pageAuthors = authorsFromPage(pages[pageIndex]);
            for (var authorIndex = 0; authorIndex < pageAuthors.length; authorIndex++)
                pushAuthorCandidate(merged, mergedByKey, pageAuthors[authorIndex]);
        }
        return merged;
    }

    // Recognize CI notifications by their reason or workflow/check subject type.
    function isCiAuthorSubject(subjectType, reason) {
        var normalizedType = String(subjectType || "").toLowerCase();
        var normalizedReason = String(reason || "").toLowerCase();
        return (
            normalizedReason === "ci_activity" ||
            normalizedType === "checksuite" ||
            normalizedType === "checkrun" ||
            normalizedType === "workflowrun"
        );
    }

    // Select the matching workflow run and prefer its triggering actor over its original actor.
    function parseBestActionRunAuthorsMulti(payloadText, splitToken, subjectTitle, updatedAt) {
        var best = { score: -1, url: "", reference: "", run: null };
        var pages = parsedPages(payloadText, splitToken);
        for (var pageIndex = 0; pageIndex < pages.length; pageIndex++)
            best = chooseBestActionRunUrl(pages[pageIndex], subjectTitle, updatedAt, best);

        var authors = [];
        var byKey = {};
        var run = best.run || null;
        if (!run) return authors;

        pushAuthorCandidate(authors, byKey, run.triggeringActor || run.triggering_actor);
        if (authors.length === 0) pushAuthorCandidate(authors, byKey, run.actor);
        if (authors.length === 0) pushAuthorCandidate(authors, byKey, run.user);
        return authors;
    }

    // Reject unsafe repository API URLs and strip query options for endpoint deduplication; the rule lives in GitHubSyntaxRules.js.
    var normalizeSubjectApiUrl = syntaxRules.normalizeSafeGitHubApiUrl;

    // Accept only numeric issue or pull-request root endpoints on the GitHub API host.
    function isThreadParentSubjectApiUrl(url) {
        var normalized = normalizeSubjectApiUrl(url);
        if (!normalized) return false;
        var parts = normalized.split("/");
        if (parts.length !== THREAD_PARENT_PATH_SEGMENT_COUNT) return false;
        if (parts[0] !== "https:" || parts[2] !== "api.github.com" || parts[REPOS_PATH_SEGMENT_INDEX] !== "repos")
            return false;
        if (parts[THREAD_KIND_PATH_SEGMENT_INDEX] !== "issues" && parts[THREAD_KIND_PATH_SEGMENT_INDEX] !== "pulls")
            return false;
        return /^\d+$/.test(parts[THREAD_NUMBER_PATH_SEGMENT_INDEX]);
    }

    // Collect distinct issue or pull-request roots referenced by a response object.
    function collectSubjectExpansionUrls(value, target, seen) {
        if (!value || typeof value !== "object") return;
        // Keep each validated subject root once across all response sections.
        function push(url) {
            var normalized = normalizeSubjectApiUrl(url);
            if (!normalized || !isThreadParentSubjectApiUrl(normalized) || seen[normalized]) return;
            seen[normalized] = true;
            target.push(normalized);
        }
        push(value.issue_url);
        push(value.pull_request_url);
        push(value.url);
    }

    // Gather subject-root endpoints from valid delimiter-separated response sections.
    function parseSubjectExpansionUrls(payloadText, splitToken) {
        var urls = [];
        var seen = {};
        var pages = parsedPages(payloadText, splitToken);
        for (var pageIndex = 0; pageIndex < pages.length; pageIndex++) {
            var parsed = pages[pageIndex];
            if (Array.isArray(parsed)) {
                for (var j = 0; j < parsed.length; j++) collectSubjectExpansionUrls(parsed[j], urls, seen);
            } else {
                collectSubjectExpansionUrls(parsed, urls, seen);
            }
        }
        return urls;
    }

    // Prefer a direct subject URL, otherwise use the best-matching workflow run URL.
    function parseSubjectWebUrlMulti(payloadText, splitToken, subjectTitle, updatedAt) {
        var best = { score: -1, url: "" };
        var pages = parsedPages(payloadText, splitToken);
        for (var pageIndex = 0; pageIndex < pages.length; pageIndex++) {
            var directUrl = directSubjectWebUrlFromObject(pages[pageIndex]);
            if (directUrl) return directUrl;
            best = chooseBestActionRunUrl(pages[pageIndex], subjectTitle, updatedAt, best);
        }
        return best.url || "";
    }

    // Prefer an explicit subject reference, otherwise use the best-matching workflow run number.
    function parseSubjectReferenceMulti(payloadText, splitToken, subjectTitle, updatedAt) {
        var best = { score: -1, url: "", reference: "" };
        var pages = parsedPages(payloadText, splitToken);
        for (var pageIndex = 0; pageIndex < pages.length; pageIndex++) {
            var directReference = directSubjectReferenceFromObject(pages[pageIndex]);
            if (directReference) return directReference;
            best = chooseBestActionRunUrl(pages[pageIndex], subjectTitle, updatedAt, best);
        }
        return best.reference || "";
    }

    // Read explicit subject or release links, including nested release objects.
    function directSubjectWebUrlFromObject(value) {
        if (!value || typeof value !== "object" || Array.isArray(value)) return "";

        var subjectWebUrl = String(value.subjectWebUrl || value.subject_web_url || "").trim();
        if (subjectWebUrl) return subjectWebUrl;

        var tagName = String(value.tagName || value.tag_name || "").trim();
        var htmlUrl = String(value.htmlUrl || value.html_url || "").trim();
        if (tagName && htmlUrl) return htmlUrl;
        if (htmlUrl && isLikelySubjectObject(value)) return htmlUrl;

        if (value.release && typeof value.release === "object") return directSubjectWebUrlFromObject(value.release);

        return "";
    }

    // Read a subject reference or workflow run number without a leading hash.
    function directSubjectReferenceFromObject(value) {
        if (!value || typeof value !== "object" || Array.isArray(value)) return "";

        var subjectReference = String(value.subjectReference || value.subject_reference || "").trim();
        if (subjectReference) return subjectReference.replace(/^#/, "");

        var runNumber = String(value.runNumber || value.run_number || "").trim();
        if (runNumber) return runNumber.replace(/^#/, "");

        return "";
    }

    // Look for subject identifiers or descriptive fields before accepting an object's html_url.
    function isLikelySubjectObject(value) {
        if (!value || typeof value !== "object") return false;
        if (value.url || value.node_id || value.id || value.number || value.sha) return true;
        if (value.tag_name || value.name || value.title || value.state) return true;
        return false;
    }

    // Match workflow, branch, conclusion and notification time before choosing a run.
    function chooseBestActionRunUrl(value, subjectTitle, updatedAt, currentBest) {
        var best = currentBest || { score: -1, url: "" };
        var runs = [];

        if (value && typeof value === "object") {
            if (value.actionRunUrl)
                return {
                    score: EXPLICIT_ACTION_RUN_URL_SCORE,
                    url: String(value.actionRunUrl),
                    reference: String(value.actionRunNumber || "")
                };
            if (isWorkflowRunObject(value)) runs.push(value);
            if (Array.isArray(value.actionRuns)) runs = runs.concat(value.actionRuns);
            if (Array.isArray(value.workflow_runs)) runs = runs.concat(value.workflow_runs);
        }

        var expectedName = workflowNameFromNotificationTitle(subjectTitle);
        var expectedBranch = branchFromNotificationTitle(subjectTitle);
        var expectedConclusion = conclusionFromNotificationTitle(subjectTitle);
        var expectedTime = Date.parse(updatedAt || "") || 0;

        for (var index = 0; index < runs.length; index++) {
            var run = runs[index] || {};
            var url = String(run.htmlUrl || run.html_url || "").trim();
            if (!url) continue;

            var score = 0;
            var runName = String(run.name || "").trim();
            var displayTitle = String(run.displayTitle || run.display_title || "").trim();
            var headBranch = String(run.headBranch || run.head_branch || "").trim();
            var conclusion = String(run.conclusion || "")
                .trim()
                .toLowerCase();
            var runNumber = String(run.runNumber || run.run_number || "").trim();

            if (expectedName) {
                if (runName.toLowerCase() === expectedName.toLowerCase()) score += RUN_NAME_MATCH_SCORE;
                else if (displayTitle.toLowerCase().indexOf(expectedName.toLowerCase()) >= 0)
                    score += RUN_DISPLAY_TITLE_MATCH_SCORE;
                else score -= RUN_NAME_MISMATCH_PENALTY;
            }

            if (expectedBranch) {
                if (headBranch === expectedBranch) score += RUN_BRANCH_MATCH_SCORE;
                else score -= RUN_BRANCH_MISMATCH_PENALTY;
            }

            if (expectedConclusion) {
                if (conclusion === expectedConclusion) score += RUN_CONCLUSION_MATCH_SCORE;
                else score -= RUN_CONCLUSION_MISMATCH_PENALTY;
            }

            var runTime = Date.parse(run.updatedAt || run.updated_at || "") || 0;
            if (expectedTime && runTime) {
                var deltaMinutes = Math.abs(runTime - expectedTime) / MILLISECONDS_PER_MINUTE;
                if (deltaMinutes <= RUN_CLOSE_TIME_WINDOW_MINUTES) score += RUN_CLOSE_TIME_SCORE;
                else if (deltaMinutes <= RUN_NEAR_TIME_WINDOW_MINUTES) score += RUN_NEAR_TIME_SCORE;
                else score -= Math.min(RUN_FAR_TIME_MAXIMUM_PENALTY, Math.floor(deltaMinutes / MINUTES_PER_HOUR));
            } else {
                score += Math.max(0, runs.length - index);
            }

            if (score > best.score) best = { score: score, url: url, reference: runNumber.replace(/^#/, ""), run: run };
        }

        return best;
    }

    // Recognize run objects by their actions URL and run-number or actor fields.
    function isWorkflowRunObject(value) {
        if (!value || typeof value !== "object" || Array.isArray(value)) return false;
        var url = String(value.htmlUrl || value.html_url || "").trim();
        if (url.indexOf("/actions/runs/") < 0) return false;
        return (
            value.runNumber !== undefined ||
            value.run_number !== undefined ||
            value.actor !== undefined ||
            value.triggeringActor !== undefined ||
            value.triggering_actor !== undefined
        );
    }

    // Read the workflow name preceding "workflow run" in a notification title.
    function workflowNameFromNotificationTitle(title) {
        var match = String(title || "").match(/^(.+?) workflow run/i);
        return match ? match[1].trim() : "";
    }

    // Read the branch following "for" and preceding the title's "branch" suffix.
    function branchFromNotificationTitle(title) {
        var match = String(title || "").match(/ for (.+) branch$/i);
        return match ? match[1].trim() : "";
    }

    // Translate the notification title's outcome into a workflow conclusion identifier.
    function conclusionFromNotificationTitle(title) {
        var normalized = String(title || "").toLowerCase();
        if (normalized.indexOf(" failed ") >= 0) return "failure";
        if (normalized.indexOf(" succeeded ") >= 0) return "success";
        if (normalized.indexOf(" cancelled ") >= 0 || normalized.indexOf(" canceled ") >= 0) return "cancelled";
        if (normalized.indexOf(" skipped ") >= 0) return "skipped";
        return "";
    }

    return {
        defaultAvatarUrlForLogin: defaultAvatarUrlForLogin,
        authorAvatarUrl: authorAvatarUrl,
        appSlugFromHtmlUrl: appSlugFromHtmlUrl,
        isGitHubAppUrl: isGitHubAppUrl,
        authorKey: authorKey,
        isLikelyGitHubLogin: syntaxRules.isSafeGitHubLogin,
        isLikelyGitHubUserObject: isLikelyGitHubUserObject,
        pushAuthorCandidate: pushAuthorCandidate,
        parseSubjectAuthors: parseSubjectAuthors,
        isPreExtractedAuthorPayload: isPreExtractedAuthorPayload,
        parseSubjectAuthorsMulti: parseSubjectAuthorsMulti,
        isCiAuthorSubject: isCiAuthorSubject,
        parseBestActionRunAuthorsMulti: parseBestActionRunAuthorsMulti,
        normalizeSubjectApiUrl: normalizeSubjectApiUrl,
        isThreadParentSubjectApiUrl: isThreadParentSubjectApiUrl,
        collectSubjectExpansionUrls: collectSubjectExpansionUrls,
        parseSubjectExpansionUrls: parseSubjectExpansionUrls,
        parseSubjectWebUrlMulti: parseSubjectWebUrlMulti,
        parseSubjectReferenceMulti: parseSubjectReferenceMulti,
        directSubjectWebUrlFromObject: directSubjectWebUrlFromObject,
        directSubjectReferenceFromObject: directSubjectReferenceFromObject,
        isLikelySubjectObject: isLikelySubjectObject,
        chooseBestActionRunUrl: chooseBestActionRunUrl,
        isWorkflowRunObject: isWorkflowRunObject,
        workflowNameFromNotificationTitle: workflowNameFromNotificationTitle,
        branchFromNotificationTitle: branchFromNotificationTitle,
        conclusionFromNotificationTitle: conclusionFromNotificationTitle
    };
}
