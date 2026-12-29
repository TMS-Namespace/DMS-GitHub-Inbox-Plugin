// GroupingView.test.qml - verifies that the grouping list builds its cards lazily and keeps the first screen fast.
import "../../../../../Helpers/GroupViewFixtures.js" as Fixtures
import QtQuick
import QtTest

TestCase {
    id: testCase

    // Number of group cards in the fixture list; enough that the later cards fall below the first screen.
    readonly property int groupCount: 30
    // Width of the list under test, in pixels.
    readonly property int listWidthPx: 480
    // Size of the test window the views are shown in, in pixels.
    readonly property int testWindowPx: 600

    // Count the group cards whose loader has finished.
    function builtCards(view) {
        let built = 0;
        for (let child of view.children) {
            if (child.item)
                built++;

        }
        return built;
    }

    // Only first screen cards may delay the popup; the rest follow, and later updates are immediate.
    function test_groupsBelowFirstScreenAreDeferred() {
        let component = Qt.createComponent("../../../../../../src/Plugin/QML/Views/InboxListViews/GroupingView.qml");
        compare(component.status, Component.Ready, component.errorString());
        let view = createTemporaryObject(component, testCase, {
            "width": listWidthPx,
            "showAuthorInfo": false
        });
        verify(view);
        view.groups = Fixtures.manyGroups(groupCount);
        verify(builtCards(view) > 0);
        verify(builtCards(view) < groupCount);
        tryVerify(() => {
            return builtCards(view) === groupCount;
        });
        tryVerify(() => {
            return view.initialBuildDone;
        });
        view.groups = Fixtures.manyGroups(groupCount + 1);
        compare(builtCards(view), groupCount + 1);
    }

    // The last card can be the first to finish loading; the others must still load over later frames.
    function test_lastCardDoesNotForceTheOthers() {
        let component = Qt.createComponent("../../../../../../src/Plugin/QML/Views/InboxListViews/GroupingView.qml");
        compare(component.status, Component.Ready, component.errorString());
        let view = createTemporaryObject(component, testCase, {
            "width": listWidthPx,
            "showAuthorInfo": false
        });
        verify(view);
        view.groups = Fixtures.manyGroups(groupCount);
        let loaders = [];
        for (let child of view.children) {
            if (child.sourceComponent)
                loaders.push(child);

        }
        compare(loaders.length, groupCount);
        let builtWhenLastLoaded = -1;
        loaders[groupCount - 1].loaded.connect(() => {
            return builtWhenLastLoaded = builtCards(view);
        });
        tryVerify(() => {
            return builtCards(view) === groupCount;
        });
        if (builtWhenLastLoaded >= 0)
            verify(builtWhenLastLoaded < groupCount);

        tryVerify(() => {
            return view.initialBuildDone;
        });
    }

    height: testWindowPx
    name: "GroupingView"
    when: windowShown
    width: testWindowPx
}
