// PluginLogger.qml - centralizes plugin diagnostics and development logging.
pragma Singleton

import ".."
import QtQuick

QtObject {
    property var output: console

    // Emit diagnostic decisions only through the central development-mode gate.
    function debug(scope, text) {
        if (!PluginConstants.loggingEnabled || (!PluginConstants.debugPerformanceLogging && !PluginConstants.profileLoggingEnabled))
            return ;

        output.warn("[GitHubInbox] " + scope + ": " + text);
    }

    // Emit a debug line stamped with the milliseconds elapsed since startMs, so lifecycle steps can be ordered.
    function debugElapsed(scope, startMs, text) {
        debug(scope, "+" + (Date.now() - startMs).toFixed(0) + "ms " + text);
    }

    // Route failures through the single logging gate without exposing credentials.
    function error(scope, text) {
        if (!PluginConstants.loggingEnabled)
            return ;

        output.error("[GitHubInbox] " + scope + ": " + text);
    }

    // Record elapsed work only when profiling is enabled and the threshold is met.
    function profile(scope, operation, durationMs, details) {
        if (!PluginConstants.loggingEnabled || !PluginConstants.profileLoggingEnabled || (!PluginConstants.profileLogAllOperations && durationMs < PluginConstants.profileSlowOperationThresholdMs))
            return ;

        let suffix = details ? (" - " + details) : "";
        output.warn("[GitHubInbox] " + scope + "." + operation + " took " + durationMs + "ms" + suffix);
    }

}
