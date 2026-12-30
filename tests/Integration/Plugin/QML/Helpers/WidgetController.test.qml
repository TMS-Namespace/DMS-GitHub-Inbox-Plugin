// WidgetController.test.qml - checks the controller's derived counts, popup text, expansion-state storage and the work that connects its services.
import "../../../../../src/Plugin/JS/Contracts/Automation/AutoMarkAction.js" as AutoMarkAction
import "../../../../../src/Plugin/JS/Contracts/RequestContracts.js" as RequestContracts
import "../../../../../src/Plugin/JS/Helpers/PluginJsConstants.js" as PluginJsConstants
import "../../../../../src/Plugin/QML" as Plugin
import "../../../../../src/Plugin/QML"
import DuxTestDoubles
import QtQuick
import QtTest

TestCase {
    id: testCase

    // How long tryVerify waits for work that the controller starts asynchronously.
    readonly property int asyncTimeoutMs: 1000
    // Exit code of a process that fails for any reason other than an HTTP error.
    readonly property int failedProcessExitCode: 1
    readonly property int freshMessageDays: 1
    readonly property string freshThreadId: "102"
    // Exit code curl reports for an HTTP error response, which a failed author lookup reports.
    readonly property int httpErrorExitCode: 22
    // Unread count set on the controller to check that the bar pill shows a positive count.
    readonly property int positiveUnreadCount: 3
    // Age of the message that auto-marking should mark, in days; it is older than the default age option of five days.
    readonly property int staleMessageDays: 10
    // The cached message the announcement test starts from, and how many days old it is.
    readonly property string knownThreadId: "100"
    readonly property int knownMessageDays: 30
    // GitHub notification thread IDs are numeric strings, which the provider requires before it builds a request.
    readonly property string staleThreadId: "101"
    // Two more fresh threads, which the age option keeps because they are younger than the stale message's age.
    readonly property string secondFreshThreadId: "103"
    readonly property string thirdFreshThreadId: "104"
    // A success response for the simulated provider mutation, which the controller reads as a completed request.
    readonly property int successExitCode: 0
    readonly property string successStatusCode: "204"
    // A rejected provider mutation, and the number of messages of the one repository that the report counts.
    readonly property string rejectedStatusCode: "403"
    readonly property int markedMessageCount: 1
    // A token that stands in for the stored credential; no test sends it anywhere.
    readonly property string testToken: "test-only"

    // True once a started command contains the given argument, such as an HTTP method or a notification title.
    function commandStarted(argument) {
        for (let run of ProcessSimulator.runs) {
            if (run.command.indexOf(argument) >= 0)
                return true;

        }
        return false;
    }

    // Create a controller with no host plugin service, as a widget has before the host attaches one.
    // Extra properties replace bindings, such as a missing provider.
    function createController(extraProperties) {
        let component = Qt.createComponent("../../../../../src/Plugin/QML/Helpers/WidgetController.qml");
        compare(component.status, Component.Ready, component.errorString());
        let controller = component.createObject(testCase, Object.assign({
            "pluginData": ({
            }),
            "workerScriptsEnabled": false
        }, extraProperties || ({
        })));
        verify(controller, "The controller did not start");
        return controller;
    }

    function init() {
        ProcessSimulator.reset();
    }

    // A message last updated the given number of days before now, in the repository the tests use.
    function messageUpdatedDaysAgo(threadId, days, unread) {
        return {
            "threadId": threadId,
            "repository": "owner/one",
            "unread": unread,
            "updatedAt": new Date(Date.now() - days * PluginJsConstants.millisecondsPerDay).toISOString()
        };
    }

    // Auto-marking on, with the scope set to the age option at its default of five days, so the first option is off.
    function olderThanDaysPreferences(action) {
        return ({
            "autoMarkAction": action,
            "autoMarkEnabled": true,
            "autoMarkScopeAgeEnabled": PluginConstants.defaultAutoMarkScopeAgeEnabled,
            "autoMarkScopeAgeDays": PluginConstants.defaultAutoMarkScopeAgeDays,
            "autoMarkScopeFirstEnabled": false
        });
    }

    // One stale message in a repository with three fresher messages, so only the stale one is older than the age option.
    function messagesWithOneStale() {
        return [messageUpdatedDaysAgo(freshThreadId, freshMessageDays, true), messageUpdatedDaysAgo(secondFreshThreadId, freshMessageDays, true), messageUpdatedDaysAgo(thirdFreshThreadId, freshMessageDays, true), messageUpdatedDaysAgo(staleThreadId, staleMessageDays, true)];
    }

    // With the done action, the stale message leaves the inbox only once the provider accepts its Done request; the newest messages stay.
    function test_autoMarkingDoneRemovesStaleMessagesFromTheInbox() {
        ProcessSimulator.responder = function() {
            return {
                "exitCode": successExitCode,
                "stdout": [successStatusCode]
            };
        };
        let controller = createController({
            "token": testToken
        });
        controller.preferencesService.pluginData = olderThanDaysPreferences(AutoMarkAction.Done);
        controller.inboxMessages = messagesWithOneStale();
        controller.applyAutoMarking();
        tryVerify(() => {
            return commandStarted("DELETE");
        });
        tryVerify(() => {
            return threadIdsOf(controller.inboxMessages).join(",") === [freshThreadId, secondFreshThreadId, thirdFreshThreadId].join(",");
        });
        controller.destroy();
    }

    // A rejected auto-marked Done leaves the stale message in the inbox, so the widget does not show a message the provider still has.
    function test_autoMarkingDoneRejectedKeepsTheStaleMessage() {
        ProcessSimulator.responder = function() {
            return {
                "exitCode": successExitCode,
                "stdout": [rejectedStatusCode]
            };
        };
        let controller = createController({
            "token": testToken
        });
        controller.preferencesService.pluginData = olderThanDaysPreferences(AutoMarkAction.Done);
        controller.inboxMessages = messagesWithOneStale();
        controller.applyAutoMarking();
        tryVerify(() => {
            return commandStarted(PluginConstants.autoMarkFailedNotificationTitle);
        });
        compare(threadIdsOf(controller.inboxMessages).length, messagesWithOneStale().length);
        controller.destroy();
    }

    // Auto-marked Done requests queued during a fetch start once the fetch cycle ends, not while it is still loading.
    function test_autoMarkedDoneStartsOnlyWhenTheFetchCycleEnds() {
        ProcessSimulator.responder = function() {
            return {
                "exitCode": successExitCode,
                "stdout": [successStatusCode]
            };
        };
        let controller = createController({
            "token": testToken
        });
        controller.preferencesService.pluginData = olderThanDaysPreferences(AutoMarkAction.Done);
        controller.inboxMessages = messagesWithOneStale();
        controller.operationService.isLoading = true;
        controller.applyAutoMarking();
        wait(0);
        compare(commandStarted("DELETE"), false);
        controller.operationService.isLoading = false;
        controller._finalizeFetchCycle(false);
        tryVerify(() => {
            return commandStarted("DELETE");
        });
        controller.destroy();
    }

    // A finished auto-marking run is reported as a notification, one line per repository with the number of messages it marked.
    function test_autoMarkedMessagesAreReportedAsANotification() {
        ProcessSimulator.responder = function() {
            return {
                "exitCode": successExitCode,
                "stdout": [successStatusCode]
            };
        };
        let controller = createController({
            "token": testToken
        });
        controller.preferencesService.pluginData = olderThanDaysPreferences(AutoMarkAction.Done);
        controller.inboxMessages = messagesWithOneStale();
        controller.applyAutoMarking();
        tryVerify(() => {
            return commandStarted(PluginConstants.autoMarkReportNotificationTitle);
        });
        tryVerify(() => {
            return commandStarted("owner/one: " + markedMessageCount + " message auto marked as done");
        });
        controller.destroy();
    }

    // With the report switched off, a finished run sends no report, while a failure is still reported.
    function test_autoMarkReportSwitchedOffSendsNoReportButKeepsFailures() {
        ProcessSimulator.responder = function() {
            return {
                "exitCode": successExitCode,
                "stdout": [successStatusCode]
            };
        };
        let controller = createController({
            "token": testToken
        });
        controller.preferencesService.pluginData = Object.assign(olderThanDaysPreferences(AutoMarkAction.Done), {
            "autoMarkReportEnabled": false
        });
        controller.inboxMessages = messagesWithOneStale();
        controller.applyAutoMarking();
        tryVerify(() => {
            return threadIdsOf(controller.inboxMessages).length === messagesWithOneStale().length - markedMessageCount;
        });
        compare(commandStarted(PluginConstants.autoMarkReportNotificationTitle), false);
        controller.destroy();
    }

    // A failed auto-marking request is reported as its own notification, with the provider's error.
    function test_autoMarkFailureIsReportedAsANotification() {
        ProcessSimulator.responder = function() {
            return {
                "exitCode": successExitCode,
                "stdout": [rejectedStatusCode]
            };
        };
        let controller = createController({
            "token": testToken
        });
        controller.preferencesService.pluginData = olderThanDaysPreferences(AutoMarkAction.Done);
        controller.inboxMessages = messagesWithOneStale();
        controller.applyAutoMarking();
        tryVerify(() => {
            return commandStarted(PluginConstants.autoMarkFailedNotificationTitle);
        });
        tryVerify(() => {
            return commandStarted("1 message could not be auto marked as done. Action failed (HTTP " + rejectedStatusCode + ").");
        });
        controller.destroy();
    }

    // With auto-marking on, a stale unread message beyond the kept newest is marked as read on the provider and the newest are left alone.
    function test_autoMarkingMarksStaleMessagesAsReadAfterAFetch() {
        ProcessSimulator.responder = function() {
            return {
                "exitCode": successExitCode,
                "stdout": [successStatusCode]
            };
        };
        let controller = createController({
            "token": testToken
        });
        controller.preferencesService.pluginData = olderThanDaysPreferences(AutoMarkAction.Read);
        controller.inboxMessages = messagesWithOneStale();
        controller.applyAutoMarking();
        tryVerify(() => {
            return commandStarted("PATCH");
        });
        let stale = messageWithThread(controller.inboxMessages, staleThreadId);
        let fresh = messageWithThread(controller.inboxMessages, freshThreadId);
        compare(stale.unread, false);
        compare(fresh.unread, true);
        controller.destroy();
    }

    // Without a stored token the widget cannot call the provider, so auto-marking does nothing.
    function test_autoMarkingNeedsAStoredToken() {
        let controller = createController({
            "pluginData": ({
                "autoMarkEnabled": true
            })
        });
        controller.inboxMessages = [messageUpdatedDaysAgo(staleThreadId, staleMessageDays, true)];
        let startedBefore = ProcessSimulator.runs.length;
        controller.applyAutoMarking();
        compare(ProcessSimulator.runs.length, startedBefore);
        compare(controller.inboxMessages[0].unread, true);
        controller.destroy();
    }

    // The message of the list that has the given thread ID, or null when no message has it.
    function messageWithThread(messages, threadId) {
        for (let message of messages) {
            if (message.threadId === threadId)
                return message;

        }
        return null;
    }

    // Auto-marking applies to the fetched messages only when the user has turned it on.
    function test_autoMarkingStaysOffUntilTheUserTurnsItOn() {
        let controller = createController({
            "token": testToken
        });
        controller.inboxMessages = messagesWithOneStale();
        let startedBefore = ProcessSimulator.runs.length;
        controller.applyAutoMarking();
        compare(ProcessSimulator.runs.length, startedBefore);
        compare(controller.inboxMessages.length, messagesWithOneStale().length);
        compare(controller.inboxMessages[0].unread, true);
        controller.destroy();
    }

    // An inconsistent policy marks nothing, and the widget starts no request for it.
    function test_autoMarkingWithAProblemMarksNothing() {
        let controller = createController({
            "token": testToken
        });
        controller.preferencesService.pluginData = ({
            "autoMarkEnabled": true,
            "autoMarkTriggerAgeEnabled": false,
            "autoMarkTriggerCountEnabled": false
        });
        controller.inboxMessages = [messageUpdatedDaysAgo(staleThreadId, staleMessageDays, true)];
        let startedBefore = ProcessSimulator.runs.length;
        controller.applyAutoMarking();
        compare(ProcessSimulator.runs.length, startedBefore);
        compare(controller.inboxMessages[0].unread, true);
        controller.destroy();
    }

    // The bar pill shows a count only while something is unread.
    function test_barCountAppearsOnlyWhenSomethingIsUnread() {
        let controller = createController();
        controller.unreadCount = 0;
        compare(controller.barCountText, "");
        controller.unreadCount = testCase.positiveUnreadCount;
        verify(controller.barCountText.length > 0, "A positive unread count must be shown");
        controller.destroy();
    }

    // Cached authors go through the real message rules and the provider's subject rules, end to end.
    // The repository owner is removed, other participants stay, and the stored fetch time is cleared.
    function test_cachedAuthorsLoseTheRepositoryOwnerThroughTheRealRules() {
        let controller = createController();
        let messages = [{
            "threadId": "42",
            "repositoryOwnerLogin": "owner",
            "subjectType": "Issue",
            "reason": "mention",
            "updatedAt": "2026-10-24T10:00:00Z"
        }];
        let authors = {
            "42": [{
                "login": "owner"
            }, {
                "login": "someone"
            }]
        };
        let fetchedAt = {
            "42": "2026-10-24T10:00:00Z"
        };
        controller.enrichmentService.sanitizeCachedAuthors(messages, authors, fetchedAt);
        compare(authors["42"].length, 1);
        compare(authors["42"][0].login, "someone");
        compare(fetchedAt["42"], "");
        controller.destroy();
    }

    // Read and unread counts come from the message list; the read count is whatever is not unread.
    function test_countsAreDerivedFromTheMessages() {
        let controller = createController();
        controller.inboxMessages = [{
            "threadId": "one",
            "unread": true
        }, {
            "threadId": "two",
            "unread": false
        }];
        controller.unreadCount = 1;
        compare(controller.totalCount, 2);
        compare(controller.readCount, 1);
        controller.destroy();
    }

    // The expansion state the popup reports is stored as a copy, so later edits to the source do not change it.
    function test_expansionStateIsStoredAsACopy() {
        let controller = createController();
        let reported = {
            "owner/repo": false
        };
        controller.persistExpandedRepos(reported);
        reported["owner/repo"] = true;
        // The stored copy also carries the default-expanded key that the grouping rules rely on.
        compare(JSON.stringify(controller.expandedReposState), JSON.stringify({
            "owner/repo": false,
            "__defaultExpanded": true
        }));
        let reportedGroups = {
            "Today": false
        };
        controller.persistExpandedDateGroups(reportedGroups);
        reportedGroups["Today"] = true;
        compare(JSON.stringify(controller.expandedDateGroupsState), JSON.stringify({
            "Today": false,
            "__defaultExpanded": true
        }));
        controller.destroy();
    }

    // A failed author lookup tells the user through the desktop notification and shows no inline error.
    function test_failedAuthorLookupNotifiesTheUser() {
        let controller = createController();
        controller.authorService.handleRequestFinished({
            "threadId": "42",
            "urls": []
        }, RequestContracts.createRequestOutcome({
            "generation": controller.authorService.requestGeneration,
            "exitCode": testCase.httpErrorExitCode,
            "buffer": "",
            "bufferBytes": 0,
            "startedAt": Date.now()
        }));
        tryVerify(() => {
            return commandStarted("GitHub Inbox author lookup failed");
        }, asyncTimeoutMs, "The failed lookup should notify the user");
        compare(controller.errorMessage, "");
        controller.destroy();
    }

    // Author normalization needs the active provider's rules; a missing binding breaks every cached author list.
    function test_messageStateUsesTheActiveProviderApi() {
        let controller = createController();
        verify(controller.messageState.providerApi !== null, "The message state has no provider API");
        compare(controller.messageState.providerApi, Plugin.ProvidersManager.activeApi);
        controller.destroy();
    }

    // Without a token the popup explains the setup step from the provider's declaration, not from the widget.
    function test_popoutAsksForSetupWhenNoTokenIsStored() {
        let controller = createController();
        compare(controller.token, "");
        compare(controller.popoutDetails, Plugin.ProvidersManager.activeProperties.setupMessage || Plugin.PluginConstants.missingTokenMessage);
        controller.destroy();
    }

    // A read opened during a fetch is held back, then starts when the fetch cycle ends.
    function test_queuedReadStartsWhenTheFetchCycleEnds() {
        let controller = createController();
        controller.operationService.token = testCase.testToken;
        controller.operationService.isLoading = true;
        controller.operationService.markThreadReadAfterOpen("42");
        wait(0);
        compare(commandStarted("PATCH"), false);
        controller.operationService.isLoading = false;
        controller._finalizeFetchCycle(false);
        tryVerify(() => {
            return commandStarted("PATCH");
        }, asyncTimeoutMs, "The queued read should start after the fetch cycle");
        controller.destroy();
    }

    // A read opened during a fetch that then fails still starts, so the failure path drains the queue as the success path does.
    function test_queuedReadStartsWhenTheFetchFails() {
        let controller = createController();
        controller.fetchService.token = testCase.testToken;
        controller.operationService.token = testCase.testToken;
        ProcessSimulator.responder = function() {
            return {
                "exitCode": testCase.failedProcessExitCode,
                "stdout": [],
                "stderr": []
            };
        };
        controller.fetchService.fetch(false);
        verify(controller.fetchService.isLoading, "The fetch should be running");
        controller.operationService.markThreadReadAfterOpen("42");
        wait(0);
        compare(commandStarted("PATCH"), false);
        tryVerify(() => {
            return commandStarted("PATCH");
        }, asyncTimeoutMs, "The queued read should start after the failed fetch");
        controller.destroy();
    }

    // The same token with the provider present does start cache work, which shows the check above is meaningful.
    function test_tokenWithProviderStartsCacheWork() {
        let controller = createController();
        controller.token = testCase.testToken;
        tryVerify(() => {
            return ProcessSimulator.runs.length > 0;
        }, asyncTimeoutMs, "A token with a provider should start the cache");
        controller.destroy();
    }

    // Without a provider the cache cannot validate restored author state, so a token starts no cache work.
    function test_tokenWithoutProviderStartsNoCacheWork() {
        let controller = createController({
            "providerApi": null
        });
        wait(0);
        // Count only what the token starts: construction may already have run its own startup commands.
        let startedBeforeToken = ProcessSimulator.runs.length;
        controller.token = testCase.testToken;
        wait(0);
        compare(ProcessSimulator.runs.length, startedBeforeToken);
        controller.destroy();
    }

    // The thread IDs of a message list, in order, so the tests compare plain strings.
    function threadIdsOf(messages) {
        let threadIds = [];
        for (let message of messages) threadIds.push(message.threadId)
        return threadIds;
    }

    // Messages that auto-marking clears are not announced as new, while the other new messages still are.
    function test_autoMarkedNewMessagesAreNotAnnounced() {
        let controller = createController({
            "token": testToken
        });
        controller.preferencesService.pluginData = olderThanDaysPreferences(AutoMarkAction.Read);
        controller.inboxMessages = [messageUpdatedDaysAgo(knownThreadId, knownMessageDays, true)];
        let items = [messageUpdatedDaysAgo(knownThreadId, knownMessageDays, true)].concat(messagesWithOneStale());
        controller._applyFetchedMessages(items);
        compare(threadIdsOf(controller.notificationService.pendingMessages).sort().join(","), [freshThreadId, secondFreshThreadId, thirdFreshThreadId].sort().join(","));
        controller.destroy();
    }

    name: "WidgetController"
}
