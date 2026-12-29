// DesktopNotificationService.test.qml - verifies source-wide error notification throttling.
import "../../../../../../src/Plugin/QML"
import "../../../../../../src/Plugin/QML/Helpers"
import QtQuick
import QtTest

TestCase {
    // Number of trailing arguments in the notify command: the separator, the title and the body.
    readonly property int messageTailArgumentCount: 3

    function init() {
        notifications.reset();
    }

    function test_alternatingErrorsShareTheCooldown() {
        verify(notifications.notifyFetchError("First error", false));
        verify(!notifications.notifyFetchError("Different error", false));
        compare(notifications.errorNotificationText, "First error");
        notifications.errorNotificationAt = Date.now() - PluginConstants.errorNotificationRepeatMs - 1;
        verify(notifications.notifyFetchError("Different error", false));
    }

    function test_manualErrorsDoNotConsumeCooldown() {
        verify(!notifications.notifyFetchError("Manual error", true));
        compare(notifications.errorNotificationAt, 0);
    }

    // Use the built-in CLI with argument separation, preserving icons, expiry and literal titles.
    function test_notificationCommandUsesDux() {
        notifications.fallbackIcon = "file:///tmp/plugin icon.png";
        let command = notifications.messageNotificationCommand([{
            "title": "--help\nignored",
            "repository": "owner/repo"
        }]);
        compare(command.slice(0, 2), ["dms", "notify"]);
        verify(command.indexOf("notify-send") < 0);
        compare(command[command.indexOf("-a") + 1], PluginConstants.notificationAppName);
        compare(command[command.indexOf("-t") + 1], String(PluginConstants.notificationExpireMs));
        compare(command[command.indexOf("-i") + 1], "/tmp/plugin icon.png");
        compare(command.slice(-messageTailArgumentCount), ["--", "New GitHub Message", "--help\nowner/repo"]);
        compare(notifications.messageNotificationCommand([]), []);
    }

    name: "DesktopNotificationService"

    DesktopNotificationService {
        id: notifications
    }

}
