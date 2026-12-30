// RepoGroupingModel.qml - groups the popup's messages by repository.
import "../../JS/Helpers/Inbox/GroupingRules.js" as GroupingRules

GroupingModel {
    // Group the messages by repository, limiting the rows shown per group.
    function buildGroups(items) {
        return GroupingRules.groupByRepository(items, groupItemLimit);
    }

}
