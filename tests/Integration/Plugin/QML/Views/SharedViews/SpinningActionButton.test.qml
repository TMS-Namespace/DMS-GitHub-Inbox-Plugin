// SpinningActionButton.test.qml - verifies the icon animation of a hovered action button, with and without reduced motion.
import "../../../../../../src/Plugin/QML" as Plugin
import QtQuick
import QtTest
import qs.Common

TestCase {
    id: testCase

    // Time for a reduce-motion hover to settle before the icon rotation is read.
    readonly property int reduceMotionSettleMs: 100
    // Size of the test window the views are shown in, in pixels.
    readonly property int testWindowPx: 600

    // The pointer entering an enabled button turns its icon once and leaves it upright.
    function test_buttonIconTurnsOnHover() {
        let component = Qt.createComponent("../../../../../../src/Plugin/QML/Views/SharedViews/SpinningActionButton.qml");
        compare(component.status, Component.Ready, component.errorString());
        let button = createTemporaryObject(component, testCase, {
            "symbol": "done"
        });
        verify(button);
        let icon = findChild(button, "buttonSymbol");
        compare(icon.rotation, 0);
        testCase.visible = true;
        mouseMove(button, button.width / 2, button.height / 2);
        tryVerify(() => {
            return icon.rotation > 0;
        });
        tryCompare(icon, "rotation", Plugin.PluginConstants.fullTurnDegrees);
        testCase.visible = false;
    }

    // Reduce motion leaves a hovered button's icon still.
    function test_reduceMotionKeepsIconStill() {
        let component = Qt.createComponent("../../../../../../src/Plugin/QML/Views/SharedViews/SpinningActionButton.qml");
        compare(component.status, Component.Ready, component.errorString());
        Theme.reduceMotion = true;
        let button = createTemporaryObject(component, testCase, {
            "symbol": "done",
            "z": 1
        });
        testCase.visible = true;
        mouseMove(button, button.width / 2, button.height / 2);
        tryVerify(() => {
            return button.hovered;
        });
        wait(reduceMotionSettleMs);
        compare(findChild(button, "buttonSymbol").rotation, 0);
        testCase.visible = false;
        Theme.reduceMotion = false;
    }

    height: testWindowPx
    name: "SpinningActionButton"
    when: windowShown
    width: testWindowPx
}
