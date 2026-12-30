// GroupingGroupView.test.qml - verifies one group card: its rows, animation, header actions, avatars and reduced motion.
import "../../../../../Helpers/GroupViewFixtures.js" as Fixtures
import QtQuick
import QtTest
import qs.Common

TestCase {
    id: testCase

    // Width of the group cards under test, in pixels, and the wider width used by the row-width test.
    readonly property int groupWidthPx: 480
    readonly property int widenedGroupWidthPx: 560
    // Largest vertical offset, in pixels, that still counts as sharing one horizontal centre line.
    readonly property real centreLineTolerancePx: 0.5
    // Size of the test window the views are shown in, in pixels.
    readonly property int testWindowPx: 600

    // A closed group builds no rows, and takes no height for them.
    function test_closedGroupBuildsNoRows() {
        let component = Qt.createComponent("../../../../../../src/Plugin/QML/Views/InboxListViews/GroupingGroupView.qml");
        compare(component.status, Component.Ready, component.errorString());
        let group = createTemporaryObject(component, testCase, {
            "width": groupWidthPx,
            "showAuthorInfo": false,
            "groupData": Fixtures.manyGroups(1)[0]
        });
        verify(group);
        verify(!findChild(group, "groupMessageRow"));
        compare(findChild(group, "groupBody").height, 0);
        group.expanded = true;
        verify(findChild(group, "groupMessageRow"));
        tryCompare(findChild(group, "groupBody"), "openFraction", 1);
    }

    // Opening and closing is animated; a card that starts open is shown at full height at once.
    function test_groupBodyAnimatesOnToggle() {
        let component = Qt.createComponent("../../../../../../src/Plugin/QML/Views/InboxListViews/GroupingGroupView.qml");
        compare(component.status, Component.Ready, component.errorString());
        let group = createTemporaryObject(component, testCase, {
            "width": groupWidthPx,
            "expanded": true,
            "showAuthorInfo": false,
            "groupData": {
                "repository": "owner/repo",
                "items": [{
                    "threadId": "one",
                    "title": "Message"
                }]
            }
        });
        verify(group);
        let body = findChild(group, "groupBody");
        verify(body);
        compare(body.openFraction, 1);
        tryVerify(() => {
            return body.height > 0;
        });
        group.expanded = false;
        verify(body.openFraction > 0);
        verify(body.height > 0);
        tryCompare(body, "openFraction", 0);
        compare(body.height, 0);
        group.expanded = true;
        verify(body.openFraction < 1);
        tryCompare(body, "openFraction", 1);
    }

    // Replacing the group data keeps the row lifecycle correct for each header style.
    function test_groupLifecycle(data) {
        let component = Qt.createComponent("../../../../../../src/Plugin/QML/Views/InboxListViews/GroupingGroupView.qml");
        compare(component.status, Component.Ready, component.errorString());
        let group = createTemporaryObject(component, testCase, {
            "width": groupWidthPx,
            "expanded": true,
            "showAuthorInfo": false,
            "showRepositoryHeader": data.repositoryHeader
        });
        verify(group);
        group.groupData = {
            "label": "Today",
            "repository": "owner/repo",
            "items": [{
                "threadId": "one",
                "title": "Message",
                "subjectType": "PullRequest",
                "unread": true,
                "repository": "owner/repo"
            }]
        };
        let row = findChild(group, "groupMessageRow");
        verify(row);
        verify(row.width > 0);
        let oldWidth = row.width;
        group.width = widenedGroupWidthPx;
        verify(row.width > oldWidth);
        group.groupData = {
            "items": []
        };
        wait(0);
        verify(!findChild(group, "groupMessageRow"));
    }

    // Both grouping modes share one card, so the row lifecycle must hold for each header style.
    function test_groupLifecycle_data() {
        return Fixtures.headerStyles();
    }

    // The group buttons and the count badge differ in height but share one horizontal center line.
    function test_headerActionsAlignWithCountBadge(data) {
        let component = Qt.createComponent("../../../../../../src/Plugin/QML/Views/InboxListViews/GroupingGroupView.qml");
        compare(component.status, Component.Ready, component.errorString());
        let group = createTemporaryObject(component, testCase, {
            "width": groupWidthPx,
            "expanded": true,
            "showAuthorInfo": false,
            "showRepositoryHeader": data.repositoryHeader,
            "groupData": Fixtures.manyGroups(1)[0]
        });
        verify(group);
        testCase.visible = true;
        let badge = findChild(group, "groupCountBadge");
        for (let name of ["groupReadButton", "groupDoneButton"]) {
            let button = findChild(group, name);
            tryVerify(() => {
                return Math.abs(button.mapToItem(group, 0, button.height / 2).y - badge.mapToItem(group, 0, badge.height / 2).y) <= centreLineTolerancePx;
            });
        }
        let done = findChild(group, "groupDoneButton");
        verify(badge.mapToItem(group, 0, 0).x - done.mapToItem(group, done.width, 0).x >= 2 * Theme.spacingXS);
        testCase.visible = false;
    }

    function test_headerActionsAlignWithCountBadge_data() {
        return Fixtures.headerStyles();
    }

    // Reduce motion shows the new state of an open group at once.
    function test_reduceMotionShowsGroupAtOnce() {
        let component = Qt.createComponent("../../../../../../src/Plugin/QML/Views/InboxListViews/GroupingGroupView.qml");
        compare(component.status, Component.Ready, component.errorString());
        Theme.reduceMotion = true;
        let group = createTemporaryObject(component, testCase, {
            "width": groupWidthPx,
            "showAuthorInfo": false,
            "groupData": Fixtures.manyGroups(1)[0]
        });
        group.expanded = true;
        compare(findChild(group, "groupBody").openFraction, 1);
        Theme.reduceMotion = false;
    }

    // Only repository groups show the repository avatar; date groups show the label alone.
    function test_repositoryAvatarShownOnlyForRepositories(data) {
        let component = Qt.createComponent("../../../../../../src/Plugin/QML/Views/InboxListViews/GroupingGroupView.qml");
        compare(component.status, Component.Ready, component.errorString());
        let group = createTemporaryObject(component, testCase, {
            "width": groupWidthPx,
            "showAuthorInfo": false,
            "showRepositoryHeader": data.repositoryHeader,
            "groupData": Fixtures.manyGroups(1)[0]
        });
        verify(group);
        // Item.visible reports effective visibility, so the TestCase must be shown first.
        testCase.visible = true;
        compare(findChild(group, "repositoryGroupAvatar").visible, data.repositoryHeader);
        testCase.visible = false;
    }

    function test_repositoryAvatarShownOnlyForRepositories_data() {
        return Fixtures.headerStyles();
    }

    // The repository header icon follows the fitted author diameter used by its message cards.
    function test_repositoryHeaderMatchesAuthorAvatars() {
        let component = Qt.createComponent("../../../../../../src/Plugin/QML/Views/InboxListViews/GroupingGroupView.qml");
        compare(component.status, Component.Ready, component.errorString());
        let group = createTemporaryObject(component, testCase, {
            "width": groupWidthPx,
            "expanded": true,
            "showAuthorInfo": true,
            "showRepositoryHeader": true,
            "titleLines": 2,
            "authorsByThread": {
                "one": [{
                    "login": "first"
                }, {
                    "login": "second"
                }, {
                    "login": "third"
                }]
            },
            "groupData": {
                "key": "owner/repo",
                "label": "owner/repo",
                "repository": "owner/repo",
                "items": [{
                    "threadId": "one",
                    "title": "Message"
                }]
            }
        });
        let row = findChild(group, "groupMessageRow");
        let repository = findChild(group, "repositoryGroupAvatar");
        verify(row);
        verify(repository);
        compare(repository.width, row.avatarSize);
        compare(repository.height, row.avatarSize);
    }

    height: testWindowPx
    name: "GroupingGroupView"
    when: windowShown
    width: testWindowPx
}
