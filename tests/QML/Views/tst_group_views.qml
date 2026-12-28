// tst_group_views.qml - verifies group delegate sizing survives resize and model teardown.

import QtQuick
import QtTest
import qs.Common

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

    // A closed group builds no rows, and takes no height for them.
    function test_closedGroupBuildsNoRows() {
        let component = Qt.createComponent("../../../src/QML/Views/RepoGroupingGroupView.qml");
        compare(component.status, Component.Ready, component.errorString());
        let group = createTemporaryObject(component, testCase, {
            width: 480,
            showAuthorInfo: false,
            groupData: manyGroups(1)[0]
        });
        verify(group);
        verify(!findChild(group, "groupMessageRow"));
        compare(findChild(group, "groupBody").height, 0);
        group.expanded = true;
        verify(findChild(group, "groupMessageRow"));
        tryCompare(findChild(group, "groupBody"), "openFraction", 1);
    }

    // Collapsed groups only take a header each, so more of them belong to the first screen.
    function test_collapsedGroupsStayOnFirstScreen() {
        let component = Qt.createComponent("../../../src/QML/Views/DeferredGroupLoader.qml");
        compare(component.status, Component.Ready, component.errorString());
        let groups = manyGroups(3);
        groups[0].items = new Array(40).fill(groups[0].items[0]);
        for (let expanded of [true, false]) {
            let loader = createTemporaryObject(component, testCase, {
                groups: groups,
                index: 2,
                modelData: groups[2],
                isExpanded: () => expanded
            });
            compare(loader.asynchronous, expanded);
        }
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
        tryVerify(() => view.initialBuildDone);
        view.groups = manyGroups(31);
        compare(builtCards(view), 31);
    }
    // The group buttons and the count badge differ in height but share one horizontal center line.
    function test_headerActionsAlignWithCountBadge(data) {
        let component = Qt.createComponent("../../../src/QML/Views/" + data.type + ".qml");
        compare(component.status, Component.Ready, component.errorString());
        let group = createTemporaryObject(component, testCase, {
            width: 480,
            expanded: true,
            showAuthorInfo: false,
            groupData: manyGroups(1)[0]
        });
        verify(group);
        testCase.visible = true;
        let badge = findChild(group, "groupCountBadge");
        for (let name of ["groupReadButton", "groupDoneButton"]) {
            let button = findChild(group, name);
            tryVerify(() => Math.abs(button.mapToItem(group, 0, button.height / 2).y - badge.mapToItem(group, 0, badge.height / 2).y) <= 0.5);
        }
        let done = findChild(group, "groupDoneButton");
        verify(badge.mapToItem(group, 0, 0).x - done.mapToItem(group, done.width, 0).x >= 2 * Theme.spacingXS);
        testCase.visible = false;
    }
    function test_headerActionsAlignWithCountBadge_data() {
        return test_groupLifecycle_data();
    }
    // The last card can be the first to finish loading; the others must still load over later frames.
    function test_lastCardDoesNotForceTheOthers() {
        let component = Qt.createComponent("../../../src/QML/Views/RepoGroupingView.qml");
        compare(component.status, Component.Ready, component.errorString());
        let view = createTemporaryObject(component, testCase, {
            width: 480,
            showAuthorInfo: false
        });
        verify(view);
        view.groups = manyGroups(30);
        let loaders = [];
        for (let child of view.children) {
            if (child.sourceComponent)
                loaders.push(child);
        }
        compare(loaders.length, 30);
        let builtWhenLastLoaded = -1;
        loaders[29].loaded.connect(() => builtWhenLastLoaded = builtCards(view));
        tryVerify(() => builtCards(view) === 30);
        if (builtWhenLastLoaded >= 0)
            verify(builtWhenLastLoaded < 30);
        tryVerify(() => view.initialBuildDone);
    }

    // Reduce motion shows the new state at once and leaves icons still.
    function test_reduceMotionSkipsAnimations() {
        let groupComponent = Qt.createComponent("../../../src/QML/Views/RepoGroupingGroupView.qml");
        let buttonComponent = Qt.createComponent("../../../src/QML/Views/SpinningActionButton.qml");
        compare(groupComponent.status, Component.Ready, groupComponent.errorString());
        compare(buttonComponent.status, Component.Ready, buttonComponent.errorString());
        Theme.reduceMotion = true;
        let group = createTemporaryObject(groupComponent, testCase, {
            width: 480,
            showAuthorInfo: false,
            groupData: manyGroups(1)[0]
        });
        group.expanded = true;
        compare(findChild(group, "groupBody").openFraction, 1);
        let button = createTemporaryObject(buttonComponent, testCase, {
            symbol: "done",
            z: 1
        });
        testCase.visible = true;
        mouseMove(button, button.width / 2, button.height / 2);
        tryVerify(() => button.hovered);
        wait(100);
        compare(findChild(button, "buttonSymbol").rotation, 0);
        testCase.visible = false;
        Theme.reduceMotion = false;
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
