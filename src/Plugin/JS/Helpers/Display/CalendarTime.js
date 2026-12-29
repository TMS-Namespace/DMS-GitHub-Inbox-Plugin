// CalendarTime.js - shared UTC calendar boundaries for notification buckets and age labels.
// Calendar units take priority over elapsed duration; weeks start on Monday.

.pragma library

.import "../PluginJsConstants.js" as PluginJsConstants
.import "../../Contracts/Inbox/DateBucket.js" as DateBucket

// Time units that turn milliseconds into the day, hour and minute boundaries used by the labels.
const HOURS_PER_DAY = 24;
const MINUTES_PER_HOUR = 60;
const SECONDS_PER_MINUTE = 60;
const MILLISECONDS_PER_DAY =
    HOURS_PER_DAY * MINUTES_PER_HOUR * SECONDS_PER_MINUTE * PluginJsConstants.millisecondsPerSecond;
// A week has seven days; the Sunday-based UTC weekday becomes Monday-based when six is added before the remainder.
const DAYS_PER_WEEK = 7;
// Unit word used in "N day(s) ago" labels for ages within the last week.
const DAY_UNIT = "day";
const SUNDAY_TO_MONDAY_SHIFT = 6;
// Elapsed times below this many seconds are labelled "just now".
const JUST_NOW_SECOND_LIMIT = 10;

// Represent a UTC calendar date independently of the local timezone and daylight saving.
function utcDayNumber(value) {
    return Math.floor(Date.UTC(value.getUTCFullYear(), value.getUTCMonth(), value.getUTCDate()) / MILLISECONDS_PER_DAY);
}

// Return the UTC weekday of a date with Monday as zero and Sunday as six.
function mondayBasedWeekday(value) {
    return (value.getUTCDay() + SUNDAY_TO_MONDAY_SHIFT) % DAYS_PER_WEEK;
}

// Compare the same calendar units for grouping and labels, retaining seconds for today's messages.
function difference(timestamp, referenceMs) {
    var currentTimestamp = referenceMs === undefined ? Date.now() : Number(referenceMs);
    if (!Number.isFinite(timestamp) || !Number.isFinite(currentTimestamp)) return null;
    var updated = new Date(timestamp);
    var now = new Date(currentTimestamp);
    if (!Number.isFinite(updated.getTime()) || !Number.isFinite(now.getTime())) return null;
    var currentDay = utcDayNumber(now);
    var updatedDay = utcDayNumber(updated);
    var currentWeek = currentDay - mondayBasedWeekday(now);
    var updatedWeek = updatedDay - mondayBasedWeekday(updated);
    return {
        years: now.getUTCFullYear() - updated.getUTCFullYear(),
        months: now.getUTCMonth() - updated.getUTCMonth(),
        weeks: Math.round((currentWeek - updatedWeek) / DAYS_PER_WEEK),
        days: currentDay - updatedDay,
        seconds: Math.max(0, Math.floor((currentTimestamp - timestamp) / PluginJsConstants.millisecondsPerSecond))
    };
}

// The three most recent days are checked first, so yesterday stays a day bucket across week, month and year boundaries.
// Other ages select the largest differing calendar unit first.
function bucketForTimestamp(timestamp, referenceMs) {
    var age = difference(timestamp, referenceMs);
    if (!age) return DateBucket.Older;
    if (age.days === 0) return DateBucket.Today;
    if (age.days === 1) return DateBucket.Yesterday;
    if (age.days === 2) return DateBucket.TwoDaysAgo;
    if (age.years > 0) return age.years === 1 ? DateBucket.PreviousYear : DateBucket.Older;
    if (age.years < 0) return DateBucket.ThisYear;
    if (age.months > 0) return age.months === 1 ? DateBucket.PreviousMonth : DateBucket.ThisYear;
    if (age.months < 0) return DateBucket.ThisMonth;
    if (age.weeks === 1) return DateBucket.PreviousWeek;
    if (age.weeks === 2) return DateBucket.TwoWeeksAgo;
    if (age.weeks > 2) return DateBucket.ThisMonth;
    return DateBucket.ThisWeek;
}

// Format a calendar-unit count without approximating months or years as durations.
function unitLabel(count, unit) {
    return count + " " + unit + (count === 1 ? "" : "s") + " ago";
}

// Use the grouping calendar boundaries before formatting sub-day elapsed time.
function relativeTimeFromIso(isoDate, referenceMs) {
    if (!isoDate) return "";
    var timestamp = Date.parse(isoDate);
    var currentTimestamp = referenceMs === undefined ? Date.now() : Number(referenceMs);
    var age = difference(timestamp, currentTimestamp);
    if (!age) return "";
    if (timestamp > currentTimestamp) return "just now";
    // Whole days within the last week come first, so yesterday across a year or month boundary is "1 day ago".
    if (age.days > 0 && age.days < DAYS_PER_WEEK) return unitLabel(age.days, DAY_UNIT);
    if (age.years > 0) return unitLabel(age.years, "year");
    if (age.months > 0) return unitLabel(age.months, "month");
    if (age.weeks > 0) return unitLabel(age.weeks, "week");
    if (age.days > 0) return unitLabel(age.days, DAY_UNIT);
    if (age.seconds < JUST_NOW_SECOND_LIMIT) return "just now";
    if (age.seconds < SECONDS_PER_MINUTE) return age.seconds + " sec ago";
    var minutes = Math.floor(age.seconds / SECONDS_PER_MINUTE);
    if (minutes < MINUTES_PER_HOUR) return minutes + " min ago";
    return Math.floor(minutes / MINUTES_PER_HOUR) + " hr ago";
}

// Split the time since a timestamp into whole hours and the remaining minutes; the result is never negative.
function elapsedHoursAndMinutes(timestamp, referenceMs) {
    var millisecondsPerMinute = SECONDS_PER_MINUTE * PluginJsConstants.millisecondsPerSecond;
    var elapsedMinutes = Math.max(0, Math.floor((Number(referenceMs) - Number(timestamp)) / millisecondsPerMinute));
    return {
        hours: Math.floor(elapsedMinutes / MINUTES_PER_HOUR),
        minutes: elapsedMinutes % MINUTES_PER_HOUR
    };
}
