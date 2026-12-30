// DateGroupingModel.test.qml - verifies date grouping: UTC calendar buckets, card age labels and the sort order of date groups.
import "../../../../../src/Plugin/JS/Helpers/Display/CalendarTime.js" as CalendarTime
import "../../../../../src/Plugin/JS/Helpers/Inbox/GroupingRules.js" as GroupingRules
import "../../../../../src/Plugin/JS/Helpers/PluginJsConstants.js" as PluginJsConstants
import "../../../../../src/Plugin/QML/Helpers"
import QtQuick
import QtTest

TestCase {
    // Milliseconds in one UTC day, used to place fixture messages a whole number of days before the reference time.
    readonly property int millisecondsPerDay: 86400000
    // Age in days of the oldest fixture message, far beyond every named date bucket.
    readonly property int oldMessageAgeDays: 900
    // Age in days of the notification whose calendar bucket depends on the reference year.
    readonly property int notificationAgeDays: 500

    function init() {
        dateModel.messages = [];
        dateModel.readFilter = "both";
        dateModel.participationFilter = "both";
    }

    function test_cardAgeMatchesGroupingCalendarBoundaries() {
        let referenceMs = Date.parse("2026-10-22T00:30:00Z");
        let updatedAt = "2026-10-20T23:30:00Z";
        compare(GroupingRules.dateBucketKey({
            "updatedAt": updatedAt
        }, referenceMs), "two_days_ago");
        compare(CalendarTime.relativeTimeFromIso(updatedAt, referenceMs), "2 days ago");
        // Monday 2026-10-19: yesterday is Sunday, in the previous week, but it stays a day bucket.
        referenceMs = Date.parse("2026-10-19T00:30:00Z");
        updatedAt = "2026-10-18T23:30:00Z";
        compare(GroupingRules.dateBucketKey({
            "updatedAt": updatedAt
        }, referenceMs), "yesterday");
        compare(CalendarTime.relativeTimeFromIso(updatedAt, referenceMs), "1 day ago");
        referenceMs = Date.parse("2026-10-22T12:00:00Z");
        updatedAt = "2026-10-12T12:00:00Z";
        compare(GroupingRules.dateBucketKey({
            "updatedAt": updatedAt
        }, referenceMs), "previous_week");
        compare(CalendarTime.relativeTimeFromIso(updatedAt, referenceMs), "1 week ago");
    }

    function test_dateBucketsUseUtcCalendarBoundaries() {
        let referenceMs = Date.parse("2026-10-22T12:00:00Z");
        function bucket(isoTimestamp) {
            return GroupingRules.dateBucketKey({
                "updatedAtMs": Date.parse(isoTimestamp)
            }, referenceMs);
        }
        compare(bucket("2026-10-22T00:00:00Z"), "today");
        compare(bucket("2026-10-21T23:59:00Z"), "yesterday");
        compare(bucket("2026-10-20T23:59:00Z"), "two_days_ago");
        compare(bucket("2026-10-19T00:00:00Z"), "this_week");
        compare(bucket("2026-10-12T00:00:00Z"), "previous_week");
        compare(bucket("2026-10-05T00:00:00Z"), "two_weeks_ago");
        compare(bucket("2026-09-30T23:59:00Z"), "previous_month");
        compare(bucket("2026-01-01T00:00:00Z"), "this_year");
        compare(bucket("2025-12-31T23:59:00Z"), "previous_year");
        compare(bucket("2024-12-31T23:59:00Z"), "older");
    }

    function test_dateGroupingRetainsDateBucketsAndSortOrder() {
        let now = Date.now();
        dateModel.messages = [{
            "threadId": "older",
            "updatedAtMs": now - millisecondsPerDay * oldMessageAgeDays,
            "unread": true,
            "participated": false
        }, {
            "threadId": "newer",
            "updatedAtMs": now - PluginJsConstants.millisecondsPerSecond,
            "unread": true,
            "participated": false
        }];
        compare(dateModel.filteredMessages[0].threadId, "newer");
        compare(dateModel.groups.length, 2);
        verify(dateModel.groups.some((group) => {
            return group.key === "today" && group.items.length === 1;
        }));
        verify(dateModel.groups.some((group) => {
            return group.key === "older" && group.items.length === 1;
        }));
    }

    function test_fiveHundredDaysAgoDependsOnUtcCalendarYear() {
        let in2026 = Date.parse("2026-10-22T12:00:00Z");
        let notificationAt = in2026 - notificationAgeDays * millisecondsPerDay;
        compare(GroupingRules.dateBucketKey({
            "updatedAtMs": notificationAt
        }, in2026), "previous_year");
        let in2027 = Date.parse("2027-10-22T12:00:00Z");
        compare(GroupingRules.dateBucketKey({
            "updatedAtMs": notificationAt
        }, in2027), "older");
    }

    // Yesterday across a year or month start is a day bucket; larger units apply once the age is at least three days.
    function test_largerCalendarUnitsTakePriorityAtYearBoundary() {
        let justAfterUtcNewYear = Date.parse("2026-01-01T00:30:00Z");
        compare(GroupingRules.dateBucketKey({
            "updatedAtMs": Date.parse("2025-12-31T23:30:00Z")
        }, justAfterUtcNewYear), "yesterday");
        let tenDaysAfterUtcNewYear = Date.parse("2026-01-10T00:30:00Z");
        compare(GroupingRules.dateBucketKey({
            "updatedAtMs": Date.parse("2025-12-30T23:30:00Z")
        }, tenDaysAfterUtcNewYear), "previous_year");
        let justAfterMonthStart = Date.parse("2026-10-01T00:30:00Z");
        compare(GroupingRules.dateBucketKey({
            "updatedAtMs": Date.parse("2026-09-30T23:30:00Z")
        }, justAfterMonthStart), "yesterday");
        let tenDaysAfterMonthStart = Date.parse("2026-10-10T00:30:00Z");
        compare(GroupingRules.dateBucketKey({
            "updatedAtMs": Date.parse("2026-09-30T23:30:00Z")
        }, tenDaysAfterMonthStart), "previous_month");
    }

    function test_weekThirtyToThirtyTwoUsesMonthBucketFirst() {
        let weekThirtyTwoWednesday = Date.parse("2026-08-05T12:00:00Z");
        let weekThirtyWednesday = Date.parse("2026-07-22T12:00:00Z");
        compare(GroupingRules.dateBucketKey({
            "updatedAtMs": weekThirtyWednesday
        }, weekThirtyTwoWednesday), "previous_month");
    }

    name: "DateGroupingModel"

    DateGroupingModel {
        id: dateModel
    }

}
