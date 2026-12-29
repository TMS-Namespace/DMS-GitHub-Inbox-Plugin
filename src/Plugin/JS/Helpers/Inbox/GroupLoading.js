// GroupLoading.js - decides which popup group cards must exist before the popup is first drawn.

.pragma library

// Every card of the repeater exists and has finished loading.
function isEveryGroupLoaded(repeater) {
    for (let index = 0; index < repeater.count; index++) {
        let loader = repeater.itemAt(index);
        if (!loader || !loader.item) return false;
    }
    return repeater.count > 0;
}

// A group is on the first screen while the groups above it take fewer rows than the first screen shows.
// A collapsed group only shows its header, which takes about one row.
function isOnFirstScreen(groups, groupIndex, firstScreenRowCount, isExpanded) {
    let rowsAbove = 0;
    for (let index = 0; index < groupIndex && index < (groups || []).length; index++)
        rowsAbove += isExpanded(groups[index]) ? (groups[index].items || []).length : 1;
    return rowsAbove < firstScreenRowCount;
}
