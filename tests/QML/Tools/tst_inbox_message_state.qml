// tst_inbox_message_state.qml - tests inbox reconciliation and notification rules.

import QtQuick
import QtTest
import "../../../src/QML/Services"
import "../../../src/QML/Tools"

TestCase {
    function test_messageEquivalenceIncludesVisibleFields() {
        let original = {
            threadId: "one",
            title: "Title",
            updatedAtMs: 100,
            unread: true
        };
        let same = {
            threadId: "one",
            title: "Title",
            updatedAtMs: 100,
            unread: true
        };
        let changed = {
            threadId: "one",
            title: "Changed",
            updatedAtMs: 100,
            unread: true
        };

        verify(messageState.messageEquivalent(original, same));
        verify(!messageState.messageEquivalent(original, changed));
        compare(messageState.recalculateUnread([original, changed]), 2);
    }
    function test_messageStateFiltersDoneAndTracksTimeBounds() {
        let messages = [
            {
                threadId: "one",
                updatedAtMs: 400,
                unread: true
            },
            {
                threadId: "two",
                updatedAtMs: 100,
                unread: false
            }
        ];
        let visible = messageState.filterDoneMessages(messages, ({
                "one": true
            }));

        compare(visible.length, 1);
        compare(messageState.oldestMessageUpdatedAtMs(messages), 100);
    }
    // Threads sliding into the page window are older than the cache and must not notify.
    function test_newMessageDetectionComparesWithCache() {
        let cached = [
            {
                threadId: "updated",
                unread: false,
                updatedAtMs: 300
            },
            {
                threadId: "unchanged",
                unread: true,
                updatedAtMs: 200
            }
        ];
        let fetched = [
            {
                threadId: "new",
                unread: true,
                updatedAtMs: 250
            },
            {
                threadId: "updated",
                unread: true,
                updatedAtMs: 400
            },
            cached[1],
            {
                threadId: "slidIn",
                unread: true,
                updatedAtMs: 100
            },
            {
                threadId: "read",
                unread: false,
                updatedAtMs: 500
            }
        ];

        compare(notifications.detectNewMessages(cached, fetched).map(item => item.threadId), ["new", "updated"]);
        compare(notifications.detectNewMessages([], fetched).length, 0);
    }
    function test_notificationCommandUsesTitlesForTwoAndGenericForMore() {
        let two = notifications.messageNotificationCommand([
            {
                title: "First title\nsecond line",
                repository: "owner/one"
            },
            {
                title: "Second title",
                repository: "owner/two"
            }
        ]);
        let twoBody = two[two.length - 1];
        verify(twoBody.indexOf("First title\nowner/one") >= 0);
        verify(twoBody.indexOf("second line") < 0);
        verify(twoBody.indexOf("Second title\nowner/two") >= 0);

        let many = notifications.messageNotificationCommand([
            {
                title: "One",
                repository: "owner/one"
            },
            {
                title: "Two",
                repository: "owner/one"
            },
            {
                title: "Three",
                repository: "owner/two"
            }
        ]);
        let manyBody = many[many.length - 1];
        compare(many[many.length - 2], "3 New GitHub Messages");
        verify(manyBody.indexOf("New GitHub messages") === 0);
        verify(manyBody.indexOf("owner/one, owner/two") >= 0);
        verify(manyBody.indexOf("One") < 0);
    }

    name: "InboxMessageState"

    InboxMessageState {
        id: messageState

        constants: ({
                expandedStateDefaultKey: "__default__",
                githubWebBaseUrl: "https://github.com",
                maxAuthorsDisplayedPerMessage: 3
            })
    }
    DesktopNotificationService {
        id: notifications

        cacheCoordinator: ({
                cachedLocalAvatarUrl: function () {
                    return "";
                }
            })
        fallbackIcon: ""
        messageState: messageState
    }
}
