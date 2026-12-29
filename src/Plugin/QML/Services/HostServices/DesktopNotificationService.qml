// DesktopNotificationService.qml - batches inbox notifications through the built-in Dux CLI.
pragma ComponentBehavior: Bound

import "../.."
import QtQuick
import Quickshell.Io

Item {
    id: service

    property var cacheCoordinator: null
    property real authorErrorNotificationAt: 0
    property real errorNotificationAt: 0
    property string errorNotificationText: ""
    property var fallbackIcon: ""
    property var messageState: null
    property bool notificationsEnabled: true
    property var pendingMessages: []
    // The active provider's display name, used in the words of every notification.
    readonly property string providerName: ProvidersManager.activeProperties.displayName || "Provider"

    // Discard deferred notifications before a failed or superseded refresh can deliver them.
    function clearPending() {
        pendingMessages = [];
    }

    // Report unread threads with activity the cache lacks; older threads entering the page window are not new.
    function detectNewMessages(cachedItems, items) {
        let cached = cachedItems || [];
        // An empty cache is a first run.
        if (!notificationsEnabled || cached.length === 0)
            return [];

        let cachedByThread = {
        };
        for (let message of cached) cachedByThread[message.threadId] = message
        let oldestCachedMs = messageState.oldestMessageUpdatedAtMs(cached);
        return (items || []).filter((message) => {
            if (!message || !message.threadId || !message.unread)
                return false;

            let previous = cachedByThread[message.threadId];
            let seenMs = previous ? messageState.messageUpdatedAtMs(previous) : oldestCachedMs;
            return messageState.messageUpdatedAtMs(message) > seenMs;
        });
    }

    // Wait until visible message updates settle before dispatching the pending notification batch.
    function flushIfReady(popoutVisible, viewApplyRunning, pendingViewCount) {
        if (pendingMessages.length === 0 || (popoutVisible && (viewApplyRunning || pendingViewCount > 0)))
            return false;

        let messages = pendingMessages;
        clearPending();
        sendMessageNotification(messages);
        return true;
    }

    // Use detailed titles for small batches and a generic summary for larger batches.
    function messageNotificationCommand(messages) {
        let items = messages || [];
        if (items.length === 0)
            return [];

        let body = "";
        if (items.length <= PluginConstants.notificationDetailedMessageLimit) {
            let parts = [];
            for (let index = 0; index < items.length; index++) {
                let title = String(items[index].title || "").split("\n")[0].trim();
                let repository = String(items[index].repository || "").trim();
                let detail = title || "New message";
                if (repository)
                    detail += "\n" + repository;

                parts.push(detail);
            }
            body = parts.join("\n\n");
        } else {
            let repositories = [];
            let seenRepositories = {
            };
            for (let index = 0; index < items.length; index++) {
                let repository = String(items[index].repository || "").trim();
                if (!repository || seenRepositories[repository])
                    continue;

                seenRepositories[repository] = true;
                repositories.push(repository);
            }
            body = "New " + providerName + " messages";
            if (repositories.length > 0)
                body += "\n" + repositories.join(", ");

        }
        let summary = items.length === 1 ? "New " + providerName + " Message" : items.length + " New " + providerName + " Messages";
        let command = [PluginConstants.desktopShellCommand, PluginConstants.desktopShellNotifySubcommand, "-a", PluginConstants.notificationAppName, "-t", String(PluginConstants.notificationExpireMs)];
        let iconPath = resolveIcon(items);
        if (iconPath)
            command.push("-i", iconPath);

        command.push("--", summary, body);
        return command;
    }

    // Report a failed author-detail lookup on its own cooldown, so it cannot hide a refresh failure.
    function notifyAuthorError() {
        let now = Date.now();
        if (authorErrorNotificationAt > 0 && now - authorErrorNotificationAt < PluginConstants.errorNotificationRepeatMs)
            return false;

        authorErrorNotificationAt = now;
        _sendErrorNotification(PluginConstants.authorFailedNotificationTitle, PluginConstants.authorFailedNotificationText);
        return true;
    }

    // Throttle all refresh error texts from this source with one cooldown; manual failures stay inline.
    function notifyFetchError(message, wasManual) {
        if (wasManual)
            return false;

        let text = String(message || (providerName + " refresh failed.")).trim();
        if (!text)
            return false;

        let now = Date.now();
        if (errorNotificationAt > 0 && now - errorNotificationAt < PluginConstants.errorNotificationRepeatMs)
            return false;

        errorNotificationText = text;
        errorNotificationAt = now;
        _sendErrorNotification(PluginConstants.refreshFailedNotificationTitle, text);
        return true;
    }

    // Show one error notification through the built-in CLI with normal urgency.
    function _sendErrorNotification(title, text) {
        notifyProcessDef.createObject(service, {
            "command": [PluginConstants.desktopShellCommand, PluginConstants.desktopShellNotifySubcommand, "-a", PluginConstants.notificationAppName, "-u", "normal", "-t", String(PluginConstants.notificationExpireMs), "--", title, text],
            "running": true
        });
    }

    // Keep the latest nonempty message batch pending until notification delivery.
    function queue(messages) {
        if (messages && messages.length > 0)
            pendingMessages = messages;

    }

    // Clear both error-notification cooldowns and the pending notification batch.
    function reset() {
        authorErrorNotificationAt = 0;
        errorNotificationAt = 0;
        errorNotificationText = "";
        clearPending();
    }

    // Prefer a cached repository avatar and fall back to the local plugin icon.
    function resolveIcon(messages) {
        if (messages.length > 0) {
            let firstOwnerLogin = String(messages[0].repositoryOwnerLogin || "").trim();
            if (firstOwnerLogin) {
                let singleOwner = true;
                for (let index = 1; index < messages.length; index++) {
                    if (String(messages[index].repositoryOwnerLogin || "").trim() !== firstOwnerLogin) {
                        singleOwner = false;
                        break;
                    }
                }
                if (singleOwner) {
                    let avatarUrl = String(messages[0].repositoryOwnerAvatarUrl || "");
                    if (avatarUrl.indexOf(PluginConstants.localFileUrlPrefix) !== 0)
                        avatarUrl = cacheCoordinator.cachedLocalAvatarUrl(firstOwnerLogin);

                    if (avatarUrl.indexOf(PluginConstants.localFileUrlPrefix) === 0)
                        return avatarUrl.substring(PluginConstants.localFileUrlPrefix.length);

                }
            }
        }
        let fallback = String(fallbackIcon || "");
        return fallback.indexOf(PluginConstants.localFileUrlPrefix) === 0 ? fallback.substring(PluginConstants.localFileUrlPrefix.length) : "";
    }

    // Dispatch a prepared notification with separate process arguments.
    function sendMessageNotification(messages) {
        let command = messageNotificationCommand(messages);
        if (command.length > 0)
            notifyProcessDef.createObject(service, {
            "command": command,
            "running": true
        });

    }

    Component {
        id: notifyProcessDef

        Process {
            onExited: destroy()
        }

    }

}
