// GroupLoading.js - decides which popup group cards must exist before the popup is first drawn.

.pragma library

// A group is on the first screen while the groups above it hold fewer rows than the first screen shows.
function isOnFirstScreen(groups, groupIndex, firstScreenRowCount) {
    let rowsAbove = 0;
    for (let index = 0; index < groupIndex && index < (groups || []).length; index++)
        rowsAbove += (groups[index].items || []).length;
    return rowsAbove < firstScreenRowCount;
}
