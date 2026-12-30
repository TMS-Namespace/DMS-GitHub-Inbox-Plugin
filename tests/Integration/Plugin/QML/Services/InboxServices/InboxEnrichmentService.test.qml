// InboxEnrichmentService.test.qml - tests cache author cleanup and enrichment selection.
import "../../../../../../src/Plugin/QML"
import QtQuick
import QtTest

TestCase {
    // Longest time in milliseconds that tryVerify waits for an asynchronous author request to be dispatched.
    readonly property int asyncTimeoutMs: 2000
    // Time in milliseconds the test waits after a request is dropped, so its stagger delay (about 540 ms for thread 42) has passed.
    readonly property int settleWaitMs: 700

    function init() {
        enrichment.loadAuthorInfo = true;
        enrichment.messages = [];
        enrichment.cancelPendingAuthorRequests();
        authorWorker.requests = [];
        cacheCoordinator.authorUpdates = [];
        cacheCoordinator.fetchedAtUpdates = [];
        enrichment.authorsByThread = ({
            "keep": [{
                "login": "contributor",
                "avatarUrl": "avatar"
            }],
            "old": [{
                "login": "contributor",
                "avatarUrl": "avatar"
            }]
        });
        authorWorker.fetchedAtUpdatedAt = ({
            "keep": "updated",
            "old": "updated"
        });
        authorWorker.fetchedUrlsByThread = ({
            "keep": {
                "url": true
            },
            "old": {
                "url": true
            }
        });
    }

    function test_enrichmentSelectionIncludesMissingRemoteAvatarAndAuthorInfo() {
        enrichment.loadAuthorInfo = false;
        let messages = [{
            "threadId": "remote-avatar",
            "repositoryOwnerLogin": "owner",
            "repositoryOwnerAvatarUrl": "https://avatar.example/owner"
        }, {
            "threadId": "local-avatar",
            "repositoryOwnerLogin": "owner",
            "repositoryOwnerAvatarUrl": "file:///cache/owner.png"
        }];
        let result = enrichment.filterMessagesNeedingEnrichment(messages);
        compare(result.length, 1);
        compare(result[0].threadId, "remote-avatar");
    }

    // Explicit arguments still take precedence, and disabling author details stops dispatch.
    function test_explicitAuthorRequestRespectsOverridesAndDisabledSetting() {
        enrichment.messages = [{
            "threadId": "42",
            "subjectType": "PullRequest",
            "subjectApiUrl": "https://api.github.com/repos/owner/repo/pulls/42"
        }];
        enrichment.requestThreadAuthors("42", "https://api.github.com/repos/owner/repo/issues/42", "Issue");
        tryVerify(function() {
            return authorWorker.requests.length === 1;
        }, asyncTimeoutMs, "The staggered author request was not dispatched");
        compare(authorWorker.requests[0].subjectType, "Issue");
        compare(authorWorker.requests[0].url, "https://api.github.com/repos/owner/repo/issues/42");
        enrichment.loadAuthorInfo = false;
        enrichment.requestThreadAuthors("42", "", "");
        compare(enrichment.pendingAuthorRequests.length, 0);
        compare(authorWorker.requests.length, 1);
    }

    // A row's request waits for its staggered delay, and a second request for the same thread joins the first.
    function test_authorRequestWaitsForStaggeredDelayAndQueuesOnce() {
        enrichment.messages = [{
            "threadId": "42",
            "subjectType": "PullRequest",
            "subjectApiUrl": "https://api.github.com/repos/owner/repo/pulls/42"
        }];
        enrichment.requestThreadAuthors("42", "", "");
        enrichment.requestThreadAuthors("42", "", "");
        compare(enrichment.pendingAuthorRequests.length, 1);
        compare(authorWorker.requests.length, 0);
        tryVerify(function() {
            return authorWorker.requests.length === 1;
        }, asyncTimeoutMs);
        compare(enrichment.pendingAuthorRequests.length, 0);
        compare(authorWorker.requests[0].url, "https://api.github.com/repos/owner/repo/pulls/42");
    }

    // Authors that arrive during the delay make the waiting request unnecessary, so it is dropped.
    function test_waitingAuthorRequestIsDroppedWhenAuthorsArrive() {
        enrichment.messages = [{
            "threadId": "42",
            "subjectType": "PullRequest",
            "subjectApiUrl": "https://api.github.com/repos/owner/repo/pulls/42"
        }];
        enrichment.requestThreadAuthors("42", "", "");
        enrichment.authorsByThread = Object.assign({
        }, enrichment.authorsByThread, {
            "42": [{
                "login": "late-author"
            }]
        });
        tryVerify(function() {
            return enrichment.pendingAuthorRequests.length === 0;
        }, asyncTimeoutMs);
        wait(settleWaitMs);
        compare(authorWorker.requests.length, 0);
    }

    // A thread that leaves the list before its delay ends is not fetched.
    function test_waitingAuthorRequestIsDroppedWhenThreadLeavesList() {
        enrichment.messages = [{
            "threadId": "42",
            "subjectType": "PullRequest"
        }];
        enrichment.requestThreadAuthors("42", "", "");
        enrichment.messages = [];
        tryVerify(function() {
            return enrichment.pendingAuthorRequests.length === 0;
        }, asyncTimeoutMs);
        wait(settleWaitMs);
        compare(authorWorker.requests.length, 0);
    }

    // Resetting the enrichment service cancels every request that still waits.
    function test_resetCancelsWaitingAuthorRequests() {
        enrichment.messages = [{
            "threadId": "42",
            "subjectType": "PullRequest",
            "subjectApiUrl": "https://api.github.com/repos/owner/repo/pulls/42"
        }];
        enrichment.requestThreadAuthors("42", "", "");
        enrichment.reset();
        compare(enrichment.pendingAuthorRequests.length, 0);
        wait(settleWaitMs);
        compare(authorWorker.requests.length, 0);
    }

    // Selection context belongs to the service and must preserve the notification timestamp/title.
    function test_explicitAuthorRequestUsesMatchingNotification() {
        enrichment.messages = [{
            "threadId": "other",
            "title": "Other"
        }, {
            "threadId": "42",
            "title": "Selected PR",
            "subjectType": "PullRequest",
            "updatedAt": "2026-10-24T10:00:00Z",
            "webUrl": "https://github.com/owner/repo/pull/42"
        }];
        enrichment.requestThreadAuthors("42", "", "");
        tryVerify(function() {
            return authorWorker.requests.length === 1;
        }, asyncTimeoutMs);
        let request = authorWorker.requests[0];
        compare(request.threadId, "42");
        compare(request.url, "https://api.github.com/repos/owner/repo/pulls/42");
        compare(request.subjectType, "PullRequest");
        compare(request.updatedAt, "2026-10-24T10:00:00Z");
        compare(request.title, "Selected PR");
        compare(request.automatic, false);
    }

    function test_pruningRetainsOnlyCurrentThreadState() {
        enrichment.pruneAuthorCaches([{
            "threadId": "keep"
        }]);
        verify(enrichment.authorsByThread.keep);
        compare(enrichment.authorsByThread.old, undefined);
        verify(authorWorker.fetchedUrlsByThread.keep);
        compare(authorWorker.fetchedUrlsByThread.old, undefined);
        compare(cacheCoordinator.prunedThreads, ["keep"]);
    }

    function test_repositoryOwnerAuthorIsRemovedAndMarkedForRefetch() {
        let cachedAuthors = ({
            "thread": [{
                "login": "repo-owner",
                "avatarUrl": "avatar"
            }, {
                "login": "contributor",
                "avatarUrl": "avatar"
            }]
        });
        let fetchedAt = ({
            "thread": "same-update"
        });
        enrichment.sanitizeCachedAuthors([{
            "threadId": "thread",
            "repositoryOwnerLogin": "repo-owner",
            "updatedAt": "same-update"
        }], cachedAuthors, fetchedAt);
        compare(cachedAuthors.thread.length, 1);
        compare(cachedAuthors.thread[0].login, "contributor");
        compare(fetchedAt.thread, "");
        compare(cacheCoordinator.authorUpdates.length, 1);
        compare(cacheCoordinator.authorUpdates[0].threadId, "thread");
    }

    name: "InboxEnrichmentService"

    InboxEnrichmentService {
        id: enrichment

        loadAuthorInfo: true

        authorWorker: QtObject {
            id: authorWorker

            property var fetchedAtUpdatedAt: ({
            })
            property var fetchedUrlsByThread: ({
            })
            property var providerApi: ({
                "fetchedAtMatches": function(value) {
                    return !!value;
                },
                "requiresSubjectReferenceResolution": function() {
                    return false;
                },
                "normalizeAuthorsForSubject": function(subjectType, reason, authors) {
                    return authors;
                },
                "requiresSubjectWebUrlResolution": function() {
                    return false;
                }
            })
            property var requests: []

            // Record dispatches without starting network work.
            function enqueueAuthorFetch(fetchRequest) {
                requests = requests.concat([{
                    "threadId": fetchRequest.threadId,
                    "url": fetchRequest.subjectApiUrl,
                    "subjectType": fetchRequest.subjectType,
                    "updatedAt": fetchRequest.updatedAt,
                    "automatic": fetchRequest.automaticPrefetch,
                    "title": fetchRequest.subjectTitle
                }]);
            }

            function hasFetchedAuthorDetailsForMessage() {
                return true;
            }

        }

        cacheCoordinator: QtObject {
            id: cacheCoordinator

            property var authorUpdates: []
            property var fetchedAtUpdates: []
            property var prunedThreads: []

            function pruneToThreads(threadIds) {
                prunedThreads = threadIds;
            }

            function updateAuthorFetchedAt(threadId, updatedAt) {
                fetchedAtUpdates = fetchedAtUpdates.concat([{
                    "threadId": threadId,
                    "updatedAt": updatedAt
                }]);
            }

            function updateChangedAuthors(authors) {
                for (let threadId in authors) authorUpdates = authorUpdates.concat([{
                    "threadId": threadId,
                    "authors": authors[threadId]
                }])
            }

        }

        // The real message rules, so owner removal runs the same code the widget uses.
        messageState: InboxMessageState {
            constants: PluginConstants
            providerApi: authorWorker.providerApi
        }

    }

}
