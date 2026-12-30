// AutoMarkAction.js - the actions that auto-marking applies to the inbox messages it selects.
// The stored values are the setting names that the saved preferences and the settings page use.

.pragma library

// Mark the selected unread messages as read; messages that are already read are left alone.
var Read = "read";
// Mark the selected messages as done, which removes them from the inbox.
var Done = "done";

// Report whether a stored value names one of the supported actions.
function isValid(value) {
    return value === Read || value === Done;
}

// Return the short name of an action, as the notifications report it, or an empty string for an unknown value.
function name(value) {
    if (value === Read) return "Read";

    if (value === Done) return "Done";

    return "";
}

// Return the text the settings page shows for an action, or an empty string for an unknown value.
function label(value) {
    if (value === Read) return "Mark as read";

    if (value === Done) return "Mark as done";

    return "";
}
