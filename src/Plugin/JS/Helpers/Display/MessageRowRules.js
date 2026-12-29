// MessageRowRules.js - pure decisions behind one inbox message row: label text, link and avatar choice, tooltip text and author-request timing.
// The provider's API object arrives as an argument and supplies every URL check; this module knows no provider's URLs and touches no UI or logging.

.pragma library

.import "../PluginJsConstants.js" as PluginJsConstants

// Staggered author requests start after a base delay plus a slot chosen from the thread id, so popup creation cannot start a burst.
const AUTHOR_REQUEST_BASE_DELAY_MS = 300;
const AUTHOR_REQUEST_SLOT_COUNT = 8;
const AUTHOR_REQUEST_SLOT_MS = 120;
// Label shown when an author gives no login and no usable profile address.
const UNKNOWN_AUTHOR_LABEL = "unknown";

// Prefer a login while retaining a usable label for app-style author profiles.
function authorDisplayName(author) {
    if (!author) return UNKNOWN_AUTHOR_LABEL;

    var display = String(author.login || "").trim();
    if (display) return display;

    var profile = String(author.htmlUrl || "").trim();
    if (!profile) return UNKNOWN_AUTHOR_LABEL;

    var slash = profile.lastIndexOf("/");
    if (slash < 0 || slash + 1 >= profile.length) return UNKNOWN_AUTHOR_LABEL;

    return profile.substring(slash + 1);
}

// Join a subject label and its reference, leaving out the reference when there is none.
function joinSubjectLabel(label, reference) {
    return reference ? label + " " + reference : label;
}

// Report whether the provider accepts a web address for a link to open.
function isOpenableWebUrl(url, providerApi) {
    if (!providerApi) return false;

    return !!providerApi.isAllowedWebUrl(String(url || ""));
}

// Build a validated profile destination without trusting arbitrary external URLs.
function authorProfileUrl(author, providerApi) {
    if (!author) return "";

    if (author.htmlUrl && providerApi && providerApi.isAllowedWebUrl(author.htmlUrl)) return author.htmlUrl;

    var login = String(author.login || "").trim();
    return providerApi ? providerApi.buildAccountWebUrl(login) : "";
}

// Render cached local files directly while validating network avatar destinations.
function authorAvatarUrl(author, providerApi) {
    if (!author) return "";

    var avatarUrl = String(author.avatarUrl || author.avatar_url || "").trim();
    // Cached files are rendered locally; the provider validator only governs network requests.
    if (avatarUrl.indexOf(PluginJsConstants.localFileUrlPrefix) === 0) return avatarUrl;

    if (avatarUrl && providerApi && providerApi.isAllowedAvatarUrl(avatarUrl)) return avatarUrl;

    var login = String(author.login || "").trim();
    return providerApi ? providerApi.buildAccountAvatarUrl(login) : "";
}

// Prefer a validated repository destination over any untrusted message URL.
function repositoryWebUrl(messageData, providerApi) {
    var repositoryUrl = String(messageData.repositoryUrl || "").trim();
    if (providerApi && providerApi.isAllowedWebUrl(repositoryUrl)) return repositoryUrl;

    var repositoryName = String(messageData.repository || "").trim();
    return providerApi ? providerApi.buildContainerWebUrl(repositoryName) : "";
}

// Choose a validated subject destination, and send unresolved release links to the repository's releases page.
function subjectWebUrl(messageData, providerApi) {
    var rawUrl = String(messageData.webUrl || "").trim();
    if (!providerApi || !providerApi.isAllowedWebUrl(rawUrl)) return repositoryWebUrl(messageData, providerApi);

    if (providerApi.isNotificationThreadWebUrl(rawUrl)) return repositoryWebUrl(messageData, providerApi);

    var subjectType = String(messageData.subjectType || "").toLowerCase();
    var subjectApiUrl = String(messageData.subjectApiUrl || "");
    if (
        subjectType === "release" &&
        subjectApiUrl.match(/\/releases\/\d+$/) &&
        rawUrl.indexOf("/releases/tag/") >= 0 &&
        !messageData.webUrlResolved
    )
        return repositoryWebUrl(messageData, providerApi) + "/releases";

    return rawUrl;
}

// Prefer a restored local repository avatar before a permitted remote fallback.
function repositoryAvatarUrl(messageData, providerApi) {
    var avatarUrl = String(messageData.repositoryOwnerAvatarUrl || "").trim();
    if (avatarUrl.indexOf(PluginJsConstants.localFileUrlPrefix) === 0) return avatarUrl;

    if (providerApi && providerApi.isAllowedAvatarUrl(avatarUrl)) return avatarUrl;

    return providerApi ? providerApi.buildAccountAvatarUrl(messageData.repositoryOwnerLogin || "") : "";
}

// List the cut-off label, the action and, last, the address a click opens; blocked addresses are left out.
function linkTooltipText(shortenedLabel, actionText, url, providerApi) {
    var lines = shortenedLabel ? [shortenedLabel, actionText] : [actionText];
    if (isOpenableWebUrl(url, providerApi)) lines.push(url);

    return lines.join("\n");
}

// An unread message is marked read after its page opens only when it has a thread to mark.
function shouldMarkReadAfterOpen(unread, threadId) {
    return !!(unread && threadId);
}

// Stagger each thread's author request by a delay derived from its id, so a burst of rows spreads out.
function authorRequestDelayMs(threadId) {
    var numericId = parseInt(threadId || "0");
    if (isNaN(numericId)) numericId = 0;

    return AUTHOR_REQUEST_BASE_DELAY_MS + (numericId % AUTHOR_REQUEST_SLOT_COUNT) * AUTHOR_REQUEST_SLOT_MS;
}

// A row needs author data when it may ask, shows authors, has a thread, has none yet and has not asked already.
// The state object carries allowed, showAuthors, alreadySent, threadId and authorCount.
function needsAuthorRequest(state) {
    return (
        !!state.allowed && !!state.showAuthors && !state.alreadySent && state.threadId !== "" && state.authorCount === 0
    );
}
