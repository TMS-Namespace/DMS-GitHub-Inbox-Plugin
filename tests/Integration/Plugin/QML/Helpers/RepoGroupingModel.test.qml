// RepoGroupingModel.test.qml - verifies repository grouping: per-repository limits, participation and read filters.
import "../../../../../src/Plugin/QML/Helpers"
import QtQuick
import QtTest

TestCase {
    // Last-updated time in milliseconds of the newest thread in the repository, which is listed first.
    readonly property int newThreadUpdatedAtMs: 3000
    // Last-updated time in milliseconds of the older thread in the same repository.
    readonly property int oldThreadUpdatedAtMs: 2000
    // Last-updated time in milliseconds of the thread in the other repository, which is the oldest.
    readonly property int otherThreadUpdatedAtMs: 1000

    function init() {
        repositoryModel.messages = [];
        repositoryModel.groupItemLimit = PluginConstants.maxGroupItemLimit;
        repositoryModel.readFilter = "both";
        repositoryModel.participationFilter = "both";
    }

    function test_repositoryGroupingFiltersAndLimits() {
        repositoryModel.groupItemLimit = 1;
        repositoryModel.messages = [{
            "threadId": "new",
            "repository": "owner/repo",
            "updatedAtMs": newThreadUpdatedAtMs,
            "unread": true,
            "participated": true
        }, {
            "threadId": "old",
            "repository": "owner/repo",
            "updatedAtMs": oldThreadUpdatedAtMs,
            "unread": false,
            "participated": false
        }, {
            "threadId": "other",
            "repository": "owner/other",
            "updatedAtMs": otherThreadUpdatedAtMs,
            "unread": true,
            "participated": false
        }];
        compare(repositoryModel.groups.length, 2);
        compare(repositoryModel.groups[0].repository, "owner/repo");
        compare(repositoryModel.groups[0].items.length, 1);
        compare(repositoryModel.groups[0].allItems.length, 2);
        compare(repositoryModel.groups[0].items[0].threadId, "new");
        repositoryModel.participationFilter = "yes";
        compare(repositoryModel.filteredMessages.length, 1);
        compare(repositoryModel.filteredMessages[0].threadId, "new");
        repositoryModel.readFilter = "yes";
        compare(repositoryModel.filteredMessages.length, 0);
    }

    name: "RepoGroupingModel"

    RepoGroupingModel {
        id: repositoryModel
    }

}
