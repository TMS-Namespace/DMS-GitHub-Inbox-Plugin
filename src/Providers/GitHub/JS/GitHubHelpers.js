// GitHubHelpers.js - GitHub-specific syntax checks, URL rules, parser wrappers and display labels.
//
// Usage:
//   import "./GitHubHelpers.js" as GitHub

.pragma library
.import "./NotificationParser.js" as Notifications
.import "../../../Plugin/JS/Contracts/PluginError.js" as PluginError
.import "./GitHubSyntaxRules.js" as SyntaxRules
.import "./Contracts/GitHubSubjectType.js" as GitHubSubjectType

var _notifications = Notifications.createParser(PluginError);

// Display and token-syntax bounds; request limits come from the provider declarations.
const CLASSIC_TOKEN_MIN_LENGTH = 40;
const TOKEN_MAX_LENGTH = 255;
// Legacy tokens are a bare hexadecimal string of this length, without the ghp_ prefix.
const LEGACY_TOKEN_HEX_LENGTH = 40;
const LEGACY_TOKEN_PATTERN = new RegExp("^[a-fA-F\\d]{" + LEGACY_TOKEN_HEX_LENGTH + "}$");

// Validate syntax only; GitHub still determines validity, expiry and granted permissions.
function validateTokenFormat(value) {
    var token = String(value || "").trim();
    if (!token) return "";
    if (!/^[A-Za-z\d_]+$/.test(token))
        return "Token must contain only ASCII letters, digits and underscores, with no internal whitespace.";
    if (LEGACY_TOKEN_PATTERN.test(token)) return "";
    if (token.indexOf("ghp_") !== 0) return "Use a classic personal access token beginning with ghp_.";
    if (token.length < CLASSIC_TOKEN_MIN_LENGTH || token.length > TOKEN_MAX_LENGTH)
        return (
            "Classic tokens must be between " +
            CLASSIC_TOKEN_MIN_LENGTH +
            " and " +
            TOKEN_MAX_LENGTH +
            " characters, including ghp_."
        );
    return "";
}

// Shared syntax rules for logins and URLs; the one implementation lives in GitHubSyntaxRules.js.
var isSafeGitHubLogin = SyntaxRules.isSafeGitHubLogin;
var isSafeGitHubApiUrl = SyntaxRules.isSafeGitHubApiUrl;
var isSafeGitHubWebUrl = SyntaxRules.isSafeGitHubWebUrl;
var isAllowedAvatarUrl = SyntaxRules.isAllowedAvatarUrl;

// Decode one notification list using the shared inbox parser.
function parseMessagesPayload(payloadText) {
    return _notifications.parseMessagesPayload(payloadText);
}

// Decode a paired inbox/participation payload using the shared inbox parser.
function parseMessagesWithParticipation(payloadText, separator) {
    return _notifications.parseMessagesWithParticipation(payloadText, separator);
}

// Merge paginated inbox and participation lists using the supplied inbox page count.
function parseMessagesWithParticipationSegments(payloadText, separator, allSegmentCount) {
    return _notifications.parseMessagesWithParticipationSegments(payloadText, separator, allSegmentCount);
}

// Resolve a notification's browser destination through the shared inbox parser.
function resolveWebUrl(notification) {
    return _notifications.resolveWebUrl(notification);
}

// Translate a subject API endpoint into a browser link using its type and title.
function apiToWebUrl(apiUrl, subjectType, subjectTitle) {
    return _notifications.apiToWebUrl(apiUrl, subjectType, subjectTitle);
}

// Map API reason identifiers to readable labels without changing filter semantics.
function reasonLabel(reason) {
    if (!reason) return "Activity";

    var normalized = String(reason).trim().toLowerCase();
    var labels = {
        assign: "Assigned",
        author: "Author",
        ci_activity: "CI Activity",
        comment: "Comment",
        manual: "Manual",
        mention: "Mention",
        review_requested: "Review Requested",
        security_alert: "Security Alert",
        state_change: "State Change",
        subscribed: "Subscribed",
        team_mention: "Team Mention"
    };
    if (labels[normalized]) return labels[normalized];

    var words = normalized.replace(/_/g, " ").split(" ");
    for (var index = 0; index < words.length; index++) {
        if (!words[index]) continue;
        words[index] = words[index].charAt(0).toUpperCase() + words[index].substring(1);
    }
    return words.join(" ");
}

// Recognize the security alert and advisory subject types, which share one icon and one label.
function isSecuritySubjectType(type) {
    return (
        type === GitHubSubjectType.RepositoryVulnerabilityAlert ||
        type === GitHubSubjectType.RepositoryAdvisory ||
        type === GitHubSubjectType.RepositoryDependabotAlert ||
        type === GitHubSubjectType.VulnerabilityAlert ||
        type === GitHubSubjectType.DependabotAlert ||
        type === GitHubSubjectType.CodeScanningAlert
    );
}

// Choose a subject icon with a usable fallback for unknown notification types.
function subjectIconName(subjectType) {
    var type = String(subjectType || "").toLowerCase();

    if (type === GitHubSubjectType.PullRequest) return "call_split";
    if (type === GitHubSubjectType.Issue) return "error_outline";
    if (type === GitHubSubjectType.Discussion) return "forum";
    if (type === GitHubSubjectType.Release) return "new_releases";
    if (type === GitHubSubjectType.Commit) return "account_tree";
    if (isSecuritySubjectType(type)) return "shield";
    if (type === GitHubSubjectType.CheckSuite) return "fact_check";

    return "notifications";
}

// Keep supported type labels readable while preserving unknown subject names.
function subjectDisplayLabel(subjectType) {
    var type = String(subjectType || "").toLowerCase();

    if (type === GitHubSubjectType.PullRequest) return "PR";
    if (
        type === GitHubSubjectType.CheckSuite ||
        type === GitHubSubjectType.CheckRun ||
        type === GitHubSubjectType.WorkflowRun
    )
        return "Workflow";
    if (type === GitHubSubjectType.Release) return "Release";
    if (type === GitHubSubjectType.Issue) return "Issue";
    if (type === GitHubSubjectType.Discussion) return "Discussion";
    if (type === GitHubSubjectType.Commit) return "Commit";
    if (isSecuritySubjectType(type)) return "Security";

    return splitCamelCase(subjectType || "Message");
}

// Prefer the resolved reference and retain its visible hash prefix.
function subjectReferenceLabel(subjectType, subjectApiUrl, webUrl, explicitReference) {
    var number = String(explicitReference || "")
        .trim()
        .replace(/^#/, "");
    if (!number) number = subjectReferenceNumber(subjectType, subjectApiUrl, webUrl);
    return number ? "#" + number : "";
}

// Extract a subject identifier without confusing workflow run IDs with run numbers.
function subjectReferenceNumber(subjectType, subjectApiUrl, webUrl) {
    var type = String(subjectType || "").toLowerCase();
    var apiUrl = String(subjectApiUrl || "");
    var pageUrl = String(webUrl || "");
    var match;

    if (type === GitHubSubjectType.PullRequest) {
        match = apiUrl.match(/\/pulls\/(\d+)(?:$|[?#])/) || pageUrl.match(/\/pull\/(\d+)(?:$|[?#])/);
        return match ? match[1] : "";
    }

    if (type === GitHubSubjectType.Issue) {
        match = apiUrl.match(/\/issues\/(\d+)(?:$|[?#])/) || pageUrl.match(/\/issues\/(\d+)(?:$|[?#])/);
        return match ? match[1] : "";
    }

    if (type === GitHubSubjectType.Discussion) {
        match = apiUrl.match(/\/discussions\/(\d+)(?:$|[?#])/) || pageUrl.match(/\/discussions\/(\d+)(?:$|[?#])/);
        return match ? match[1] : "";
    }

    if (
        type === GitHubSubjectType.CheckSuite ||
        type === GitHubSubjectType.CheckRun ||
        type === GitHubSubjectType.WorkflowRun
    ) {
        match =
            apiUrl.match(/\/actions\/runs\/(\d+)(?:$|[?#])/) ||
            apiUrl.match(/\/check-(?:suites|runs)\/(\d+)(?:$|[?#])/);
        return match ? match[1] : "";
    }

    return "";
}

// Give unknown API identifiers a readable fallback label.
function splitCamelCase(value) {
    var text = String(value || "").trim();
    if (!text) return "Message";
    return text.replace(/([a-z\d])([A-Z])/g, "$1 $2");
}
