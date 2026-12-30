// DeferredGroupLoader.test.qml - verifies that collapsed groups load without blocking the first screen.
import "../../../../../Helpers/GroupViewFixtures.js" as Fixtures
import QtQuick
import QtTest

TestCase {
    id: testCase

    // Number of groups in the fixture list; the loader under test is the one for the third group.
    readonly property int groupCount: 3
    // Item count that makes the first group heavy enough to matter for the first screen.
    readonly property int heavyGroupItemCount: 40
    // Size of the test window the views are shown in, in pixels.
    readonly property int testWindowPx: 600

    // Collapsed groups only take a header each, so more of them belong to the first screen.
    function test_collapsedGroupsStayOnFirstScreen() {
        let component = Qt.createComponent("../../../../../../src/Plugin/QML/Views/InboxListViews/DeferredGroupLoader.qml");
        compare(component.status, Component.Ready, component.errorString());
        let groups = Fixtures.manyGroups(groupCount);
        groups[0].items = new Array(heavyGroupItemCount).fill(groups[0].items[0]);
        for (let expanded of [true, false]) {
            let loader = createTemporaryObject(component, testCase, {
                "groups": groups,
                "index": 2,
                "modelData": groups[2],
                "isExpanded": () => {
                    return expanded;
                }
            });
            compare(loader.asynchronous, expanded);
        }
    }

    height: testWindowPx
    name: "DeferredGroupLoader"
    when: windowShown
    width: testWindowPx
}
