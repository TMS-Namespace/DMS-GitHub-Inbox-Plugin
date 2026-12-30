// GroupViewFixtures.js - builds the group and message fixtures that the grouping view tests share.

// Build one single-row group per index, each with its own repository name, so every group is distinct.
function manyGroups(count) {
    let groups = [];
    for (let index = 0; index < count; index++)
        groups.push({
            key: "owner/repo" + index,
            label: "owner/repo" + index,
            repository: "owner/repo" + index,
            items: [
                {
                    threadId: String(index),
                    title: "Message"
                }
            ]
        });
    return groups;
}

// The two header styles every group card must support: date groups and repository groups.
function headerStyles() {
    return [
        {
            tag: "date",
            repositoryHeader: false
        },
        {
            tag: "repository",
            repositoryHeader: true
        }
    ];
}
