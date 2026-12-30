// ProviderApi.js - the facade contract every git provider's API implements for the host.
// The host sends and receives only these neutral operations; provider endpoints, headers, scripts and protocols stay inside the provider.

.pragma library

var requiredMethods = [
    "validateCredential",
    "buildInboxFetchRequest",
    "readFetchSummary",
    "describeFetchFailure",
    "buildInboxParseRequest",
    "buildThreadActionRequest",
    "buildContainerReadRequest",
    "buildMarkAllReadRequest",
    "readMutationResult",
    "buildAuthorExpansionRequest",
    "buildAuthorFetchRequest",
    "buildAuthorParseRequest",
    "buildAvatarDownloadRequest",
    "buildAccountAvatarUrl",
    "buildAccountWebUrl",
    "buildContainerWebUrl",
    "isSafeLogin",
    "isAllowedAvatarUrl",
    "isAllowedApiUrl",
    "isAllowedWebUrl",
    "reasonLabel",
    "subjectIconName",
    "subjectDisplayLabel",
    "subjectReferenceLabel",
    "isCiSubjectType",
    "filterAuthorsForSubject",
    "normalizeAuthorsForSubject",
    "requiresSubjectReferenceResolution",
    "requiresSubjectWebUrlResolution",
    "shouldFetchAuthorDetailsForMessage",
    "shouldExpandFromRequestedUrls",
    "authorFetchedAtValue",
    "fetchedAtMatches",
    "repositoryWebUrlForMessage",
    "isNotificationThreadWebUrl"
];

// Create an API contract with empty metadata and null methods for the provider to implement.
function create() {
    return {
        providerId: "",
        properties: null,
        authorTools: null,
        validateCredential: null,
        buildInboxFetchRequest: null,
        readFetchSummary: null,
        describeFetchFailure: null,
        buildInboxParseRequest: null,
        buildThreadActionRequest: null,
        buildContainerReadRequest: null,
        buildMarkAllReadRequest: null,
        readMutationResult: null,
        buildAuthorExpansionRequest: null,
        buildAuthorFetchRequest: null,
        buildAuthorParseRequest: null,
        buildAvatarDownloadRequest: null,
        buildAccountAvatarUrl: null,
        buildAccountWebUrl: null,
        buildContainerWebUrl: null,
        isSafeLogin: null,
        isAllowedAvatarUrl: null,
        isAllowedApiUrl: null,
        isAllowedWebUrl: null,
        reasonLabel: null,
        subjectIconName: null,
        subjectDisplayLabel: null,
        subjectReferenceLabel: null,
        isCiSubjectType: null,
        filterAuthorsForSubject: null,
        normalizeAuthorsForSubject: null,
        requiresSubjectReferenceResolution: null,
        requiresSubjectWebUrlResolution: null,
        shouldFetchAuthorDetailsForMessage: null,
        shouldExpandFromRequestedUrls: null,
        authorFetchedAtValue: null,
        fetchedAtMatches: null,
        repositoryWebUrlForMessage: null,
        isNotificationThreadWebUrl: null
    };
}

// Check the API's provider identity, declaration reference, author tools and required method implementations.
function validate(api, properties) {
    var errors = [];
    if (!api || typeof api !== "object") return ["Provider API must be an object."];
    if (api.providerId !== properties.providerId)
        errors.push("Provider API identifier does not match its declaration.");
    if (api.properties !== properties) errors.push("Provider API must use its validated properties declaration.");
    if (!api.authorTools || typeof api.authorTools !== "object")
        errors.push("Provider API must supply its author tools.");
    for (var methodIndex = 0; methodIndex < requiredMethods.length; methodIndex++) {
        var methodName = requiredMethods[methodIndex];
        if (typeof api[methodName] !== "function")
            errors.push("Provider API is missing required method " + methodName + ".");
    }
    return errors;
}
