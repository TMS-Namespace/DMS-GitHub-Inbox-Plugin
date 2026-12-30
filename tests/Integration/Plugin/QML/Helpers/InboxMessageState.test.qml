// InboxMessageState.test.qml - tests inbox reconciliation and notification rules.
import "../../../../../src/Plugin/QML"
import "../../../../../src/Plugin/QML/Helpers"
import QtQuick
import QtTest

TestCase {
    // Last-updated time in milliseconds shared by the equivalent message copies.
    readonly property int equivalentUpdatedAtMs: 100
    // Last-updated time in milliseconds of the newest message in the time-bounds scenario.
    readonly property int newestUpdatedAtMs: 400
    // Last-updated time in milliseconds of the oldest message, which sets the lower time bound.
    readonly property int oldestUpdatedAtMs: 100
    // Cached copy of the thread that was updated, older than its fetched copy.
    readonly property int cachedUpdatedAtMs: 300
    // Last-updated time in milliseconds of the thread that is unchanged between cache and fetch.
    readonly property int unchangedUpdatedAtMs: 200
    // Last-updated time in milliseconds of a brand-new thread that the cache does not have.
    readonly property int newThreadUpdatedAtMs: 250
    // Last-updated time in milliseconds of the cached thread after it was updated remotely.
    readonly property int refreshedUpdatedAtMs: 400
    // Last-updated time in milliseconds of a thread sliding into the page window, older than the cache.
    readonly property int slidInUpdatedAtMs: 100
    // Last-updated time in milliseconds of a thread that is already read.
    readonly property int readThreadUpdatedAtMs: 500

    function test_messageEquivalenceIncludesVisibleFields() {
        let original = {
            "threadId": "one",
            "title": "Title",
            "updatedAtMs": equivalentUpdatedAtMs,
            "unread": true
        };
        let same = {
            "threadId": "one",
            "title": "Title",
            "updatedAtMs": equivalentUpdatedAtMs,
            "unread": true
        };
        let changed = {
            "threadId": "one",
            "title": "Changed",
            "updatedAtMs": equivalentUpdatedAtMs,
            "unread": true
        };
        verify(stateUnderTest.messageEquivalent(original, same));
        verify(!stateUnderTest.messageEquivalent(original, changed));
        compare(stateUnderTest.recalculateUnread([original, changed]), 2);
    }

    function test_messageStateFiltersDoneAndTracksTimeBounds() {
        let messages = [{
            "threadId": "one",
            "updatedAtMs": newestUpdatedAtMs,
            "unread": true
        }, {
            "threadId": "two",
            "updatedAtMs": oldestUpdatedAtMs,
            "unread": false
        }];
        let visible = stateUnderTest.filterDoneMessages(messages, ({
            "one": true
        }));
        compare(visible.length, 1);
        compare(stateUnderTest.oldestMessageUpdatedAtMs(messages), oldestUpdatedAtMs);
    }

    // Threads sliding into the page window are older than the cache and must not notify.
    function test_newMessageDetectionComparesWithCache() {
        let cached = [{
            "threadId": "updated",
            "unread": false,
            "updatedAtMs": cachedUpdatedAtMs
        }, {
            "threadId": "unchanged",
            "unread": true,
            "updatedAtMs": unchangedUpdatedAtMs
        }];
        let fetched = [{
            "threadId": "new",
            "unread": true,
            "updatedAtMs": newThreadUpdatedAtMs
        }, {
            "threadId": "updated",
            "unread": true,
            "updatedAtMs": refreshedUpdatedAtMs
        }, cached[1], {
            "threadId": "slidIn",
            "unread": true,
            "updatedAtMs": slidInUpdatedAtMs
        }, {
            "threadId": "read",
            "unread": false,
            "updatedAtMs": readThreadUpdatedAtMs
        }];
        compare(notifications.detectNewMessages(cached, fetched).map((item) => {
            return item.threadId;
        }), ["new", "updated"]);
        compare(notifications.detectNewMessages([], fetched).length, 0);
    }

    function test_notificationCommandUsesTitlesForTwoAndGenericForMore() {
        let two = notifications.messageNotificationCommand([{
            "title": "First title\nsecond line",
            "repository": "owner/one"
        }, {
            "title": "Second title",
            "repository": "owner/two"
        }]);
        let twoBody = two[two.length - 1];
        verify(twoBody.indexOf("First title\nowner/one") >= 0);
        verify(twoBody.indexOf("second line") < 0);
        verify(twoBody.indexOf("Second title\nowner/two") >= 0);
        let many = notifications.messageNotificationCommand([{
            "title": "One",
            "repository": "owner/one"
        }, {
            "title": "Two",
            "repository": "owner/one"
        }, {
            "title": "Three",
            "repository": "owner/two"
        }]);
        let manyBody = many[many.length - 1];
        compare(many[many.length - 2], "3 New GitHub Messages");
        verify(manyBody.indexOf("New GitHub messages") === 0);
        verify(manyBody.indexOf("owner/one, owner/two") >= 0);
        verify(manyBody.indexOf("One") < 0);
    }

    name: "InboxMessageState"

    InboxMessageState {
        id: stateUnderTest

        constants: ({
            "expandedStateDefaultKey": "__default__",
            "githubWebBaseUrl": "https://github.com",
            "maxAuthorsDisplayedPerMessage": ProvidersManager.activeProperties.maximumDisplayedAuthors
        })
    }

    DesktopNotificationService {
        id: notifications

        cacheCoordinator: ({
            "cachedLocalAvatarUrl": function() {
                return "";
            }
        })
        fallbackIcon: ""
        messageState: stateUnderTest
    }

}
