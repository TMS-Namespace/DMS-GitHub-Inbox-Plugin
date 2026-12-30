// GitHubSyntaxRules.js - the one set of GitHub login and URL syntax rules, shared by the helpers, the author parser and the worker.
// Rules: Pure functions over strings. Plain script (no pragma or import directives) so a worker can include it and modules can import it.
// Its constants are declared here, not imported, because the worker includes this file with Qt.include.

// The suffix that marks a GitHub App or bot account login.
var BOT_LOGIN_SUFFIX = "[bot]";
// The longest run of characters allowed between a login's first and last character.
var LOGIN_INNER_MAXIMUM_LENGTH = 78;
// The most digits an avatar size query may carry.
var AVATAR_SIZE_MAXIMUM_DIGITS = 4;
// A repository API path needs at least three segments: owner, repository and one resource segment.
var REPOSITORY_API_PATH_MINIMUM_SEGMENTS = 3;
// Percent escapes that a path or query must never contain: control characters, DEL, quote, hash, percent sign,
// slash, backslash, angle brackets and backtick.
var UNSAFE_PERCENT_ESCAPE_SOURCE = "%(?:0[\\dA-Fa-f]|1[\\dA-Fa-f]|7[Ff]|22|27|23|25|2[Ff]|5[Cc]|3[Cc]|3[Ee]|60)";
// A percent sign that is not followed by two hexadecimal digits.
var MALFORMED_PERCENT_ENCODING_PATTERN = new RegExp("%(?![A-Fa-f\\d]{2})");
var UNSAFE_PERCENT_ENCODING_PATTERN = new RegExp(UNSAFE_PERCENT_ESCAPE_SOURCE);
var LOGIN_PATTERN = new RegExp("^[A-Za-z\\d](?:[A-Za-z\\d._-]{0," + LOGIN_INNER_MAXIMUM_LENGTH + "}[A-Za-z\\d])?$");
// GitHub App icons, optionally with a ?size= query of at most AVATAR_SIZE_MAXIMUM_DIGITS digits.
var APP_ICON_URL_PATTERN = new RegExp(
    "^https://github\\.com/apps/[A-Za-z\\d][A-Za-z\\d._-]*\\.png(?:\\?size=\\d{1," + AVATAR_SIZE_MAXIMUM_DIGITS + "})?$"
);

// Allow account names and the optional [bot] suffix before constructing account URLs.
function isSafeGitHubLogin(value) {
    var login = String(value || "").trim();
    if (!login) return false;

    var hasBotSuffix = login.slice(-BOT_LOGIN_SUFFIX.length) === BOT_LOGIN_SUFFIX;
    var baseLogin = hasBotSuffix ? login.slice(0, -BOT_LOGIN_SUFFIX.length) : login;
    return LOGIN_PATTERN.test(baseLogin);
}

// Reject unsafe repository API URLs and return the URL without its query, or an empty string when it is unsafe.
function normalizeSafeGitHubApiUrl(value) {
    var normalized = String(value || "").trim();
    if (!normalized) return "";
    var prefix = "https://api.github.com/repos/";
    if (normalized.indexOf(prefix) !== 0 || /[\s'"<>\\#`]/.test(normalized)) return "";
    var queryIndex = normalized.indexOf("?");
    var pathAndQuery = normalized.substring(prefix.length);
    var query = queryIndex < 0 ? "" : normalized.substring(queryIndex + 1);
    if (queryIndex >= 0 && !/^[A-Za-z\d._~=&-]*$/.test(query)) return "";
    var path = queryIndex < 0 ? pathAndQuery : pathAndQuery.substring(0, pathAndQuery.indexOf("?"));
    var pathSegments = path.split("/");
    if (pathSegments.length < REPOSITORY_API_PATH_MINIMUM_SEGMENTS) return "";
    for (var index = 0; index < pathSegments.length; index++) {
        var segment = pathSegments[index];
        if (!segment || segment === "." || segment === ".." || !/^[A-Za-z\d._-]+$/.test(segment)) return "";
    }
    if (queryIndex >= 0) normalized = normalized.substring(0, queryIndex);
    return normalized;
}

// Accept repository API URLs with safe path segments and simple query parameters.
function isSafeGitHubApiUrl(value) {
    return normalizeSafeGitHubApiUrl(value) !== "";
}

// Allow GitHub app icons and avatar-host URLs, rejecting unsafe paths and encoded characters.
function isAllowedAvatarUrl(value) {
    var url = String(value || "").trim();
    if (APP_ICON_URL_PATTERN.test(url)) return true;

    var prefix = "https://avatars.githubusercontent.com/";
    if (url.indexOf(prefix) !== 0 || /[\s'"<>\\#`]/.test(url)) return false;

    var pathAndQuery = url.substring(prefix.length);
    var queryIndex = pathAndQuery.indexOf("?");
    var avatarPath = queryIndex < 0 ? pathAndQuery : pathAndQuery.substring(0, queryIndex);
    var query = queryIndex < 0 ? "" : pathAndQuery.substring(queryIndex + 1);
    if (!avatarPath || (queryIndex >= 0 && !/^[A-Za-z\d._~=&-]*$/.test(query))) return false;
    if (
        !/^[A-Za-z\d._~%/-]+$/.test(avatarPath) ||
        MALFORMED_PERCENT_ENCODING_PATTERN.test(avatarPath) ||
        UNSAFE_PERCENT_ENCODING_PATTERN.test(avatarPath)
    )
        return false;

    var pathSegments = avatarPath.split("/");
    for (var index = 0; index < pathSegments.length; index++)
        if (!pathSegments[index] || pathSegments[index] === "." || pathSegments[index] === "..") return false;
    return true;
}

// Restrict browser links to github.com paths and queries without unsafe URL characters.
function isSafeGitHubWebUrl(value) {
    var url = String(value || "").trim();
    var prefix = "https://github.com/";
    if (url.indexOf(prefix) !== 0 || /[\s'"<>\\#`]/.test(url)) return false;

    var pathAndQuery = url.substring(prefix.length);
    var queryIndex = pathAndQuery.indexOf("?");
    var path = queryIndex < 0 ? pathAndQuery : pathAndQuery.substring(0, queryIndex);
    var query = queryIndex < 0 ? "" : pathAndQuery.substring(queryIndex + 1);
    if (
        queryIndex >= 0 &&
        (!/^[A-Za-z\d._~%=&+-]*$/.test(query) ||
            MALFORMED_PERCENT_ENCODING_PATTERN.test(query) ||
            UNSAFE_PERCENT_ENCODING_PATTERN.test(query))
    )
        return false;

    if (
        !/^[A-Za-z\d._~%/-]+$/.test(path) ||
        MALFORMED_PERCENT_ENCODING_PATTERN.test(path) ||
        UNSAFE_PERCENT_ENCODING_PATTERN.test(path)
    )
        return false;

    var pathSegments = path.split("/");
    for (var index = 0; index < pathSegments.length; index++)
        if (!pathSegments[index] || pathSegments[index] === "." || pathSegments[index] === "..") return false;
    return true;
}
