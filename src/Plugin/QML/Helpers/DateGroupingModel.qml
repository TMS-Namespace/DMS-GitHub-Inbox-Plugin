// DateGroupingModel.qml - groups the popup's messages by date bucket.
import "../../JS/Helpers/Inbox/GroupingRules.js" as GroupingRules

GroupingModel {
    // Group the messages into date buckets relative to now, limiting the rows shown per group.
    function buildGroups(items) {
        return GroupingRules.groupByDate(items, groupItemLimit, Date.now());
    }

}
