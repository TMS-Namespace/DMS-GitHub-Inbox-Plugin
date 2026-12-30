// InboxRules.js - provider-neutral rules for inbox settings, avatar queues and count labels.
// Providers supply their own validators as arguments; this module knows no provider's URLs or formats.

.pragma library

.import "../PluginJsConstants.js" as PluginJsConstants

// Poll interval in seconds used when the caller's default is missing or not a number.
const FALLBACK_POLL_INTERVAL_SECONDS = 120;

// Accept the host's persisted boolean forms and fall back for missing values.
function pluginDataBool(value, defaultValue) {
    if (value === undefined || value === "") return !!defaultValue;
    if (typeof value === "boolean") return value;
    var normalized = String(value).toLowerCase();
    return normalized === "true" || normalized === "1" || normalized === "yes";
}

// Respect the provider minimum when converting saved polling preferences.
function pollIntervalMs(value, defaultIntervalSeconds, minimumIntervalSeconds) {
    var fallbackSeconds = Math.max(1, parseInt(defaultIntervalSeconds) || FALLBACK_POLL_INTERVAL_SECONDS);
    var minimumSeconds = Math.max(1, parseInt(minimumIntervalSeconds) || fallbackSeconds);
    var seconds = parseInt(value || String(fallbackSeconds));
    if (isNaN(seconds) || seconds < minimumSeconds) return fallbackSeconds * PluginJsConstants.millisecondsPerSecond;
    return seconds * PluginJsConstants.millisecondsPerSecond;
}

// Count the unread messages in a list; missing entries are not counted.
function countUnreadItems(items) {
    var source = items || [];
    var unreadCount = 0;
    for (var index = 0; index < source.length; index++) {
        if (source[index] && source[index].unread) unreadCount++;
    }
    return unreadCount;
}

// Keep the bar count compact without changing the underlying count.
function formatCountValue(value) {
    var safe = Math.max(0, parseInt(value || 0));
    if (safe > PluginJsConstants.unreadCountDisplayMaximum) return PluginJsConstants.unreadCountDisplayMaximum + "+";
    return String(safe);
}

// Choose the visible count from the caller's read-filter policy.
function formatBarCount(unreadCount, totalCount, includeRead) {
    var unread = Math.max(0, parseInt(unreadCount || 0));
    var total = Math.max(0, parseInt(totalCount || 0));
    var read = Math.max(0, total - unread);

    if (includeRead) return formatCountValue(unread) + "/" + formatCountValue(read) + "/" + formatCountValue(total);
    return formatCountValue(unread) + "/" + formatCountValue(total);
}

// Deduplicate queued and active avatars before applying the queue capacity; the provider's validators decide what is safe.
function appendBoundedAvatarRequests(
    currentQueue,
    incomingRequests,
    blockedLogins,
    maximumQueueLength,
    isSafeLogin,
    isAllowedAvatarUrl
) {
    var nextQueue = Array.isArray(currentQueue) ? currentQueue.slice(0) : [];
    var maximumLength = Math.max(0, parseInt(maximumQueueLength) || 0);
    var queuedLogins = {};
    var blocked = blockedLogins || {};
    for (var queuedIndex = 0; queuedIndex < nextQueue.length; queuedIndex++) {
        var queuedLogin = String((nextQueue[queuedIndex] && nextQueue[queuedIndex].login) || "");
        if (queuedLogin) queuedLogins[queuedLogin] = true;
    }

    var requests = incomingRequests || [];
    for (var requestIndex = 0; requestIndex < requests.length; requestIndex++) {
        if (nextQueue.length >= maximumLength) break;

        var request = requests[requestIndex] || {};
        var login = String(request.login || "").trim();
        var remoteUrl = String(request.remoteUrl || "").trim();
        if (!isSafeLogin(login) || !isAllowedAvatarUrl(remoteUrl) || blocked[login] || queuedLogins[login]) continue;

        queuedLogins[login] = true;
        nextQueue.push({ login: login, remoteUrl: remoteUrl });
    }

    return nextQueue;
}
