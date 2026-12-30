// CacheStateRules.test.js - verifies the pure staging, merging and value-choice rules that the cache service applies to its state.

"use strict";

const assert = require("node:assert/strict");
const { createRegistry, loadModule } = require("../../../../../Helpers/QmlJavaScript");
const rules = loadModule("src/Plugin/JS/Helpers/Cache/CacheStateRules.js", createRegistry());

// A usable remote refresh time, in milliseconds since the epoch.
const SAMPLE_FETCH_TIME_MS = 1000;
// Thread ids are strings in the product; these keys name the thread used by the fetch-time and pruning cases.
const FETCH_THREAD_ID = "42";
const THIRD_THREAD_ID = "3";

// Results come from a separate VM context, so they are copied into this realm before comparing.
const clean = (value) => JSON.parse(JSON.stringify(value));

// Copies keep their entries but never share identity with the source, so bindings see a change.
const source = { a: [1] };
const copied = rules.copyMap(source);
assert.deepEqual(clean(copied), source);
assert.notEqual(copied, source);
assert.deepEqual(clean(rules.copyWithEntry(source, "b", [2])), { a: [1], b: [2] });
assert.deepEqual(source, { a: [1] });

// A staged fetch time that is missing becomes an empty marker, which means no marker is known.
assert.equal(rules.withStagedFetchTime({}, "42", undefined)["42"], "");
assert.equal(rules.withStagedFetchTime({}, "42", "marker")["42"], "marker");

// Staging reports a change only when there was at least one thread, and treats a missing list as empty.
assert.deepEqual(clean(rules.stageChangedAuthors({}, {})), { changed: false, nextPending: {} });
const staged = clean(rules.stageChangedAuthors({ 1: [] }, { 2: null, [THIRD_THREAD_ID]: [{ login: "x" }] }));
assert.equal(staged.changed, true);
assert.deepEqual(staged.nextPending, { 1: [], 2: [], [THIRD_THREAD_ID]: [{ login: "x" }] });

// An avatar path is staged only with a login and a URL that differs from both the saved and staged values.
assert.equal(rules.isAvatarPathStageNeeded({}, {}, "", "file:///a.png"), false);
assert.equal(rules.isAvatarPathStageNeeded({}, {}, "octo", ""), false);
assert.equal(rules.isAvatarPathStageNeeded({ octo: "file:///a.png" }, {}, "octo", "file:///a.png"), false);
assert.equal(rules.isAvatarPathStageNeeded({}, { octo: "file:///a.png" }, "octo", "file:///a.png"), false);
assert.equal(rules.isAvatarPathStageNeeded({ octo: "file:///old.png" }, {}, "octo", "file:///a.png"), true);

// The displayed avatar prefers a staged path, then a saved path, then the remote URL.
assert.equal(rules.chooseAvatarUrl("https://remote/a.png", "", {}, {}), "https://remote/a.png");
assert.equal(rules.chooseAvatarUrl("", "octo", {}, {}), "");
assert.equal(
    rules.chooseAvatarUrl(
        "https://remote/a.png",
        "octo",
        { octo: "file:///staged.png" },
        { octo: "file:///saved.png" }
    ),
    "file:///staged.png"
);
assert.equal(
    rules.chooseAvatarUrl("https://remote/a.png", "octo", {}, { octo: "file:///saved.png" }),
    "file:///saved.png"
);
assert.equal(rules.chooseAvatarUrl("https://remote/a.png", "octo", {}, {}), "https://remote/a.png");

// A staged fetch marker wins over the saved one, even when the staged marker is empty.
assert.equal(
    rules.chooseFetchTime(FETCH_THREAD_ID, { [FETCH_THREAD_ID]: "staged" }, { [FETCH_THREAD_ID]: "saved" }),
    "staged"
);
assert.equal(rules.chooseFetchTime(FETCH_THREAD_ID, { [FETCH_THREAD_ID]: "" }, { [FETCH_THREAD_ID]: "saved" }), "");
assert.equal(rules.chooseFetchTime(FETCH_THREAD_ID, {}, { [FETCH_THREAD_ID]: "saved" }), "saved");
assert.equal(rules.chooseFetchTime(FETCH_THREAD_ID, {}, {}), "");

// A local avatar exists when either the saved or the staged map knows the login.
assert.equal(rules.hasAvatarPath({ octo: "file:///a.png" }, {}, "octo"), true);
assert.equal(rules.hasAvatarPath({}, { octo: "file:///a.png" }, "octo"), true);
assert.equal(rules.hasAvatarPath({}, {}, "octo"), false);

// Logins are map keys, so inherited members such as "constructor" are never read as avatar values.
assert.equal(rules.ownValue({ octo: "file:///a.png" }, "constructor"), undefined);
assert.equal(rules.isAvatarPathStageNeeded({}, {}, "constructor", "file:///a.png"), true);
assert.equal(rules.chooseAvatarUrl("https://remote/a.png", "constructor", {}, {}), "https://remote/a.png");
assert.equal(rules.hasAvatarPath({}, {}, "constructor"), false);
assert.deepEqual(clean(rules.planStagedMerge({}, {}, { constructor: "file:///new.png" }, {})).avatarWrites, {
    constructor: "file:///new.png"
});

// Pruning keeps only the listed threads and returns a new map.
assert.deepEqual(clean(rules.retainThreadEntries({ 1: ["a"], 2: ["b"], [THIRD_THREAD_ID]: ["c"] }, ["1", "3", "9"])), {
    1: ["a"],
    [THIRD_THREAD_ID]: ["c"]
});
assert.deepEqual(clean(rules.retainThreadEntries({ 1: ["a"] }, ["1"])), { 1: ["a"] });
assert.deepEqual(clean(rules.retainThreadEntries({ constructor: ["a"] }, ["1"])), {});

// Only a finite, positive time may become the remote refresh time.
assert.equal(rules.isUsableFetchTime(SAMPLE_FETCH_TIME_MS), true);
assert.equal(rules.isUsableFetchTime(0), false);
assert.equal(rules.isUsableFetchTime(-1), false);
assert.equal(rules.isUsableFetchTime(NaN), false);
assert.equal(rules.isUsableFetchTime("1000"), false);

// A merge plan keeps staged authors, writes new fetch markers, deletes empty ones, and skips unchanged avatars.
const plan = clean(
    rules.planStagedMerge(
        { 1: [{ login: "octo" }], 2: undefined },
        { 1: "marker", 2: "" },
        { octo: "file:///same.png", other: "file:///new.png", empty: "" },
        { octo: "file:///same.png" }
    )
);
assert.equal(plan.hasChanges, true);
assert.deepEqual(plan.authorWrites, { 1: [{ login: "octo" }], 2: [] });
assert.deepEqual(plan.fetchTimeWrites, { 1: "marker" });
assert.deepEqual(plan.fetchTimeDeletes, ["2"]);
assert.deepEqual(plan.avatarWrites, { other: "file:///new.png" });
const emptyPlan = clean(rules.planStagedMerge({}, {}, { octo: "file:///same.png" }, { octo: "file:///same.png" }));
assert.equal(emptyPlan.hasChanges, false);
assert.deepEqual(emptyPlan.avatarWrites, {});

console.log("CacheStateRules tests passed");
