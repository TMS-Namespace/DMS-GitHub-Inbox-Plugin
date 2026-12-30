// InboxParserBackgroundWorker.js - background parser for GitHub inbox messages

// Include stateless libraries in this worker context; QML uses their normal module imports.
Qt.include("../../../Plugin/JS/Contracts/PluginError.js");
var PluginError = { create: create, isPluginError: isPluginError, fromException: fromException };
Qt.include("./NotificationParser.js");
var Notifications = createParser(PluginError);

// Local mirrors of the GitHub provider and plugin constants this worker needs.
// WorkerScript files cannot access QML singletons or import the provider's JavaScript constants, so the values are declared here.
// Keep them equal to GitHubConstants.js, which the provider API sends with each request, and to the plugin's constants.
// Declared with var, not const: the WorkerScript engine shares one scope across Qt.include'd files, and const values from
// one included file were read back wrong here (a chunk phase became 60), so every file the worker includes uses var.
var FETCH_PAYLOAD_SPLIT_TOKEN = "__GH_PARTICIPATING_SPLIT__";
// Default number of messages per result chunk, used when a request does not name a chunk size.
var MESSAGES_PARSE_CHUNK_SIZE = 40;
// The smallest chunk size a request may ask for; smaller values fall back to the default.
var MINIMUM_MESSAGES_PARSE_CHUNK_SIZE = 20;
// Size in pixels of the avatar images that the account and application avatar URLs request.
var AVATAR_DEFAULT_SIZE_PX = 128;
// Message phase name for a chunk of parsed messages, as the inbox worker consumer expects it.
var MESSAGE_PHASE_CHUNK = "chunk";

// Qt.include brings the GitHub syntax rules and the shared author parser into this worker; the builders match the declared avatar URLs.
Qt.include("./GitHubSyntaxRules.js");
Qt.include("./AuthorParser.js");
var AuthorParser = createAuthorParser(
    {
        accountAvatarUrl: function (login) {
            return (
                "https://avatars.githubusercontent.com/" + encodeURIComponent(login) + "?size=" + AVATAR_DEFAULT_SIZE_PX
            );
        },
        appAvatarUrl: function (htmlUrl, slug) {
            return htmlUrl + ".png?size=" + AVATAR_DEFAULT_SIZE_PX;
        }
    },
    { isSafeGitHubLogin: isSafeGitHubLogin, normalizeSafeGitHubApiUrl: normalizeSafeGitHubApiUrl }
);

WorkerScript.onMessage = function (message) {
    // ---- Author JSON parsing requested by AuthorBackgroundWorker -----------
    if (message.action === "parseAuthors") {
        var authors = [];
        var expansionUrls = [];
        var subjectWebUrl = "";
        var subjectReference = "";
        var reportedParseError = "";
        try {
            if (message.buffer) {
                authors = AuthorParser.parseSubjectAuthorsMulti(message.buffer, message.splitToken || "");
                subjectWebUrl = AuthorParser.parseSubjectWebUrlMulti(
                    message.buffer,
                    message.splitToken || "",
                    message.subjectTitle || "",
                    message.updatedAt || ""
                );
                subjectReference = AuthorParser.parseSubjectReferenceMulti(
                    message.buffer,
                    message.splitToken || "",
                    message.subjectTitle || "",
                    message.updatedAt || ""
                );
                if (message.shouldExpand)
                    expansionUrls = AuthorParser.parseSubjectExpansionUrls(message.buffer, message.splitToken || "");
                if (AuthorParser.isCiAuthorSubject(message.subjectType || "", message.reason || "")) {
                    var runAuthors = AuthorParser.parseBestActionRunAuthorsMulti(
                        message.buffer,
                        message.splitToken || "",
                        message.subjectTitle || "",
                        message.updatedAt || ""
                    );
                    if (runAuthors.length > 0) authors = runAuthors;
                }
            }
        } catch (parseError) {
            // Always answer: the author worker releases this request's in-flight slot only when a result arrives.
            // A failed parse yields no authors for this request instead of leaving it in flight, and the reason travels with the result.
            reportedParseError =
                parseError && parseError.message ? String(parseError.message) : "unknown parse failure";
            authors = [];
            expansionUrls = [];
            subjectWebUrl = "";
            subjectReference = "";
        }
        WorkerScript.sendMessage({
            action: "authorsResult",
            generation: message.generation || 0,
            threadId: message.threadId || "",
            updatedAt: message.updatedAt || "",
            requestedUrls: message.requestedUrls || [],
            automaticPrefetch: !!message.automaticPrefetch,
            subjectType: message.subjectType || "",
            reason: message.reason || "",
            shouldExpand: !!message.shouldExpand,
            fallbackAuthor: message.fallbackAuthor || null,
            authors: authors,
            subjectWebUrl: subjectWebUrl,
            subjectReference: subjectReference,
            expansionUrls: expansionUrls,
            parseError: reportedParseError
        });
        return;
    }
    // -----------------------------------------------------------------------
    try {
        var parsed = Notifications.parseMessagesWithParticipationSegments(
            message.payloadText || "",
            message.separator || FETCH_PAYLOAD_SPLIT_TOKEN,
            message.allSegmentCount || 0,
            message.participatingSegmentCount || 0
        );

        if (parsed.error) {
            WorkerScript.sendMessage({
                seq: message.seq || 0,
                error: parsed.error
            });
            return;
        }

        var filtered = [];
        var unread = 0;

        for (var index = 0; index < parsed.items.length; index++) {
            var item = parsed.items[index];
            item.participated = !!item.participated;
            if (item.unread) unread++;
            filtered.push(item);
        }

        var sequence = message.seq || 0;
        var chunkSize = parseInt(message.chunkSize || MESSAGES_PARSE_CHUNK_SIZE);
        if (isNaN(chunkSize) || chunkSize < MINIMUM_MESSAGES_PARSE_CHUNK_SIZE) chunkSize = MESSAGES_PARSE_CHUNK_SIZE;

        WorkerScript.sendMessage({
            seq: sequence,
            phase: "begin",
            unreadCount: unread,
            totalCount: filtered.length
        });

        if (filtered.length === 0) {
            WorkerScript.sendMessage({
                seq: sequence,
                phase: MESSAGE_PHASE_CHUNK,
                items: [],
                isLast: true
            });
            return;
        }

        for (var offset = 0; offset < filtered.length; offset += chunkSize) {
            var end = Math.min(filtered.length, offset + chunkSize);
            WorkerScript.sendMessage({
                seq: sequence,
                phase: MESSAGE_PHASE_CHUNK,
                items: filtered.slice(offset, end),
                isLast: end >= filtered.length
            });
        }
    } catch (error) {
        let failure = PluginError.fromException(error, "Failed to parse inbox messages payload.");
        WorkerScript.sendMessage({
            seq: message.seq || 0,
            error: failure.userMessage,
            failure: failure
        });
    }
};

// ---- Author and subject-detail parsing in the worker thread ---------------
