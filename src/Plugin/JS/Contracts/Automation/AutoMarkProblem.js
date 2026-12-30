// AutoMarkProblem.js - the reasons an auto-marking policy is inconsistent and must not run.
// The settings page lists these reasons, and the rules refuse to select any message while one applies.

.pragma library

// Auto-marking is on, but neither the age condition nor the count condition is turned on.
var NoTrigger = "no_trigger";
// Auto-marking is on, but neither the age option nor the first option is turned on.
var NoScope = "no_scope";

// Report whether a stored value names one of the supported problems.
function isValid(value) {
    return value === NoTrigger || value === NoScope;
}

// Return the sentence the settings page shows for a problem, or an empty string for an unknown value.
function label(value) {
    if (value === NoTrigger)
        return "Turn on at least one condition: older than a number of days, or more than a number of messages.";

    if (value === NoScope) return "Turn on at least one option for which messages to mark.";

    return "";
}
