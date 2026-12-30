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

    // Author-lookup failures notify once per cooldown, without hiding a refresh failure or sharing its timestamp.
    function test_authorFailuresHaveTheirOwnCooldown() {
        verify(notifications.notifyAuthorError());
        verify(!notifications.notifyAuthorError());
        compare(notifications.errorNotificationAt, 0);
        verify(notifications.notifyFetchError("Refresh error", false));
        notifications.authorErrorNotificationAt = Date.now() - PluginConstants.errorNotificationRepeatMs - 1;
        verify(notifications.notifyAuthorError());
    }

    // Changing the account clears the author cooldown along with the refresh cooldown.
    function test_resetClearsTheAuthorCooldown() {
        verify(notifications.notifyAuthorError());
        notifications.reset();
        compare(notifications.authorErrorNotificationAt, 0);
        verify(notifications.notifyAuthorError());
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

    // Auto-marking failures have their own cooldown: they do not share the refresh cooldown, and changing the account clears them.
    function test_autoMarkFailuresHaveTheirOwnCooldown() {
        verify(notifications.notifyAutoMarkError("Action failed"));
        verify(!notifications.notifyAutoMarkError("Another failure"));
        compare(notifications.errorNotificationAt, 0);
        verify(notifications.notifyFetchError("Refresh error", false));
        notifications.reset();
        compare(notifications.autoMarkErrorNotificationAt, 0);
        verify(notifications.notifyAutoMarkError("Action failed"));
    }

    // A report without a failure is sent only when notifications are on, and sends no failure notification.
    function test_autoMarkReportFollowsTheNotificationSetting() {
        notifications.notificationsEnabled = false;
        verify(!notifications.notifyAutoMarkSettled(["owner/one: 1 message auto marked as done"], ""));
        compare(notifications.autoMarkErrorNotificationAt, 0);
        notifications.notificationsEnabled = true;
        verify(notifications.notifyAutoMarkSettled(["owner/one: 1 message auto marked as done"], ""));
        verify(!notifications.notifyAutoMarkSettled([], ""));
    }

    // The report uses low urgency, and a failure uses normal urgency, as a refresh failure does.
    function test_notificationCommandCarriesItsUrgency() {
        let report = notifications.notificationCommand(PluginConstants.autoMarkReportNotificationTitle, "owner/one: 1 message auto marked as done", PluginConstants.notificationLowUrgency);
        compare(report[report.indexOf("-u") + 1], PluginConstants.notificationLowUrgency);
        compare(report.slice(-messageTailArgumentCount), ["--", PluginConstants.autoMarkReportNotificationTitle, "owner/one: 1 message auto marked as done"]);
        let failure = notifications.notificationCommand(PluginConstants.autoMarkFailedNotificationTitle, "1 message failed.", PluginConstants.notificationNormalUrgency);
        compare(failure[failure.indexOf("-u") + 1], PluginConstants.notificationNormalUrgency);
    }

    name: "DesktopNotificationService"

    DesktopNotificationService {
        id: notifications
    }

}
