// WidgetController.test.qml - checks the controller's derived counts, popup text and expansion-state storage on its own.
import "../../../../../src/Plugin/QML" as Plugin
import QtQuick
import QtTest

TestCase {
    id: testCase

    // Unread count set on the controller to check that the bar pill shows a positive count.
    readonly property int positiveUnreadCount: 3

    // Create a controller with no host plugin service, as a widget has before the host attaches one.
    function createController() {
        let component = Qt.createComponent("../../../../../src/Plugin/QML/Helpers/WidgetController.qml");
        compare(component.status, Component.Ready, component.errorString());
        let controller = component.createObject(testCase, {
            "pluginData": ({
            }),
            "workerScriptsEnabled": false
        });
        verify(controller, "The controller did not start");
        return controller;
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
