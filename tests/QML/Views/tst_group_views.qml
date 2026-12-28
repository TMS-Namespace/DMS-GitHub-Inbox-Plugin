// tst_group_views.qml - verifies group delegate sizing survives resize and model teardown.

import QtQuick
import QtTest

TestCase {
    id: testCase

    // Count the group cards whose loader has finished.
    function builtCards(view) {
        let built = 0;
        for (let child of view.children) {
            if (child.item)
                built++;
        }
        return built;
    }

    // Single row groups with distinct repository names.
    function manyGroups(count) {
        let groups = [];
        for (let index = 0; index < count; index++)
            groups.push({
                repository: "owner/repo" + index,
                items: [
                    {
                        threadId: String(index),
                        title: "Message"
                    }
                ]
            });
        return groups;
    }

    // The pointer entering an enabled button turns its icon once and leaves it upright.
    function test_buttonIconTurnsOnHover() {
        let component = Qt.createComponent("../../../src/QML/Views/SpinningActionButton.qml");
        compare(component.status, Component.Ready, component.errorString());
        let button = createTemporaryObject(component, testCase, {
            symbol: "done"
        });
        verify(button);
        let icon = findChild(button, "buttonSymbol");
        compare(icon.rotation, 0);
        testCase.visible = true;
        mouseMove(button, button.width / 2, button.height / 2);
        tryVerify(() => icon.rotation > 0);
        tryCompare(icon, "rotation", 360);
        testCase.visible = false;
    }

    // Opening and closing is animated; a card that starts open is shown at full height at once.
    function test_groupBodyAnimatesOnToggle() {
        let component = Qt.createComponent("../../../src/QML/Views/RepoGroupingGroupView.qml");
        compare(component.status, Component.Ready, component.errorString());
        let group = createTemporaryObject(component, testCase, {
            width: 480,
            expanded: true,
            showAuthorInfo: false,
            groupData: {
                repository: "owner/repo",
                items: [
                    {
                        threadId: "one",
                        title: "Message"
                    }
                ]
            }
        });
        verify(group);
        let body = findChild(group, "groupBody");
        verify(body);
        compare(body.openFraction, 1);
        tryVerify(() => body.height > 0);
        group.expanded = false;
        verify(body.openFraction > 0);
        verify(body.height > 0);
        tryCompare(body, "openFraction", 0);
        compare(body.height, 0);
        group.expanded = true;
        verify(body.openFraction < 1);
        tryCompare(body, "openFraction", 1);
    }
    function test_groupLifecycle(data) {
        let component = Qt.createComponent("../../../src/QML/Views/" + data.type + ".qml");
        compare(component.status, Component.Ready, component.errorString());
        let group = createTemporaryObject(component, testCase, {
            width: 480,
            expanded: true,
            showAuthorInfo: false
        });
        verify(group);
        group.groupData = {
            label: "Today",
            repository: "owner/repo",
            items: [
                {
                    threadId: "one",
                    title: "Message",
                    subjectType: "PullRequest",
                    unread: true,
                    repository: "owner/repo"
                }
            ]
        };
        let row = findChild(group, "groupMessageRow");
        verify(row);
        verify(row.width > 0);
        let oldWidth = row.width;
        group.width = 560;
        verify(row.width > oldWidth);
        group.groupData = {
            items: []
        };
        wait(0);
        verify(!findChild(group, "groupMessageRow"));
    }

    // Both grouping modes share the same row lifecycle but have independent containers.
    function test_groupLifecycle_data() {
        return [
            {
                tag: "date",
                type: "DateGroupingGroupView"
            },
            {
                tag: "repository",
                type: "RepoGroupingGroupView"
            }
        ];
    }

    // Only first screen cards may delay the popup; the rest follow, and later updates are immediate.
    function test_groupsBelowFirstScreenAreDeferred() {
        let component = Qt.createComponent("../../../src/QML/Views/RepoGroupingView.qml");
        compare(component.status, Component.Ready, component.errorString());
        let view = createTemporaryObject(component, testCase, {
            width: 480,
            showAuthorInfo: false
        });
        verify(view);
        view.groups = manyGroups(30);
        verify(builtCards(view) > 0);
        verify(builtCards(view) < 30);
        tryVerify(() => builtCards(view) === 30);
        verify(view.initialBuildDone);
        view.groups = manyGroups(31);
        compare(builtCards(view), 31);
    }
    // The repository header icon follows the fitted author diameter used by its message cards.
    function test_repositoryHeaderMatchesAuthorAvatars() {
        let component = Qt.createComponent("../../../src/QML/Views/RepoGroupingGroupView.qml");
        compare(component.status, Component.Ready, component.errorString());
        let group = createTemporaryObject(component, testCase, {
            width: 480,
            expanded: true,
            showAuthorInfo: true,
            titleLines: 2,
            authorsByThread: {
                one: [
                    {
                        login: "first"
                    },
                    {
                        login: "second"
                    },
                    {
                        login: "third"
                    }
                ]
            },
            groupData: {
                repository: "owner/repo",
                items: [
                    {
                        threadId: "one",
                        title: "Message"
                    }
                ]
            }
        });
        let row = findChild(group, "groupMessageRow");
        let repository = findChild(group, "repositoryGroupAvatar");
        verify(row);
        verify(repository);
        compare(repository.width, row.avatarSize);
        compare(repository.height, row.avatarSize);
    }

    height: 600
    name: "GroupViews"
    when: windowShown
    width: 600
}
