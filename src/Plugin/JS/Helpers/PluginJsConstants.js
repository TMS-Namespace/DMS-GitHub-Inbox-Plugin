// PluginJsConstants.js - shared constant values for the plugin's pure JavaScript modules, imported by Helpers and Storage.
// Values only; no functions, no logic. A value used by one file alone stays at the top of that file.

.pragma library

// Prefix that turns a local file path into a URL the QML image and process code can load.
var localFileUrlPrefix = "file://";

// Program that runs the plugin's helper scripts, such as the cache commands.
var shellInterpreter = "bash";

// Milliseconds in one second, used to convert saved intervals and timestamps between seconds and milliseconds.
var millisecondsPerSecond = 1000;

// Milliseconds in one day, used to turn "older than N days" settings and calendar boundaries into elapsed time.
var millisecondsPerDay = 86400000;

// Largest unread count shown as a plain number; anything higher is shown as the maximum followed by a plus sign.
var unreadCountDisplayMaximum = 999;

// Label shown for a message whose repository name is missing; shared by the grouping rules and the message row.
var unknownRepositoryLabel = "Unknown repository";
