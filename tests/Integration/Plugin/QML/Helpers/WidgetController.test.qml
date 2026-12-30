// WidgetController.test.qml - checks the controller's derived counts, popup text, expansion-state storage and the work that connects its services.
import "../../../../../src/Plugin/JS/Contracts/RequestContracts.js" as RequestContracts
import "../../../../../src/Plugin/QML" as Plugin
import DuxTestDoubles
import QtQuick
import QtTest

TestCase {
    id: testCase

    // Unread count set on the controller to check that the bar pill shows a positive count.
    readonly property int positiveUnreadCount: 3
    // Exit code curl reports for an HTTP error response, which a failed author lookup reports.
    readonly property int httpErrorExitCode: 22
    // Exit code of a process that fails for any reason other than an HTTP error.
    readonly property int failedProcessExitCode: 1
    // How long tryVerify waits for work that the controller starts asynchronously.
    readonly property int asyncTimeoutMs: 1000
    // A token that stands in for the stored credential; no test sends it anywhere.
    readonly property string testToken: "test-only"

    function init() {
        ProcessSimulator.reset();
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

    // True once a started command contains the given argument, such as an HTTP method or a notification title.
    function commandStarted(argument) {
        for (let run of ProcessSimulator.runs) {
            if (run.command.indexOf(argument) >= 0)
                return true;

        }
        return false;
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

    // The same token with the provider present does start cache work, which shows the check above is meaningful.
    function test_tokenWithProviderStartsCacheWork() {
        let controller = createController();
        controller.token = testCase.testToken;
        tryVerify(() => {
            return ProcessSimulator.runs.length > 0;
        }, asyncTimeoutMs, "A token with a provider should start the cache");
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

    // The bar pill shows a count only while something is unread.
    function test_barCountAppearsOnlyWhenSomethingIsUnread() {
        let controller = createController();
        controller.unreadCount = 0;
        compare(controller.barCountText, "");
        controller.unreadCount = testCase.positiveUnreadCount;
        verify(controller.barCountText.length > 0, "A positive unread count must be shown");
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

    // Author normalization needs the active provider's rules; a missing binding breaks every cached author list.
    function test_messageStateUsesTheActiveProviderApi() {
        let controller = createController();
        verify(controller.messageState.providerApi !== null, "The message state has no provider API");
        compare(controller.messageState.providerApi, Plugin.ProvidersManager.activeApi);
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

    // Without a token the popup explains the setup step from the provider's declaration, not from the widget.
    function test_popoutAsksForSetupWhenNoTokenIsStored() {
        let controller = createController();
        compare(controller.token, "");
        compare(controller.popoutDetails, Plugin.ProvidersManager.activeProperties.setupMessage || Plugin.PluginConstants.missingTokenMessage);
        controller.destroy();
    }

    name: "WidgetController"
}
