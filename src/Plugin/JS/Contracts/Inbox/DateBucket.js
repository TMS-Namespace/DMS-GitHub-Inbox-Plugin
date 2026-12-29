// DateBucket.js - the age buckets that group inbox messages by their UTC calendar distance from the reference time.
// The values are the bucket keys stored in grouping results; the popup titles and their order live in GroupingRules.js.

.pragma library

// Messages from the reference day and the two UTC calendar days before it.
var Today = "today";
var Yesterday = "yesterday";
var TwoDaysAgo = "two_days_ago";
// Messages from earlier in the current Monday-based week.
var ThisWeek = "this_week";
// Messages from the previous Monday-based week and from the one before it.
var PreviousWeek = "previous_week";
var TwoWeeksAgo = "two_weeks_ago";
// Messages from the current calendar month that are older than two weeks.
var ThisMonth = "this_month";
// Messages from the previous calendar month.
var PreviousMonth = "previous_month";
// Messages from earlier in the current calendar year.
var ThisYear = "this_year";
// Messages from the previous calendar year.
var PreviousYear = "previous_year";
// Messages older than the previous calendar year, or with no usable timestamp.
var Older = "older";
