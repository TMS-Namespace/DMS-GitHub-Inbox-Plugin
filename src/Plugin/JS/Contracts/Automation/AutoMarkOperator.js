// AutoMarkOperator.js - how the enabled conditions, or the enabled marking options, combine: one of them is enough (or), or all of them are needed (and).
// The stored values are the setting names that the saved preferences and the settings page use.

.pragma library

// The choice holds when at least one enabled condition or option holds.
var Or = "or";
// The choice holds only when every enabled condition or option holds.
var And = "and";

// Report whether a stored value names one of the supported operators.
function isValid(value) {
    return value === Or || value === And;
}

// Return the text the settings page shows for an operator, or an empty string for an unknown value.
function label(value) {
    if (value === Or) return "Or";

    if (value === And) return "And";

    return "";
}
