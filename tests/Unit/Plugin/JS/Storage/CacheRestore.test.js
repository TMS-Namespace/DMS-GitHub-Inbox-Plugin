// CacheRestore.test.js - verifies the restore decisions: avatar paths, URL repairs, validation plans and damaged-cache wording.

"use strict";

const assert = require("node:assert/strict");
const { createRegistry, loadModule } = require("../../../../Helpers/QmlJavaScript");
const restore = loadModule("src/Plugin/JS/Storage/CacheRestore.js", createRegistry());

// Results come from a separate VM context, so they are copied into this realm before comparing.
const clean = (value) => JSON.parse(JSON.stringify(value));

// Only avatar records that resolve to a safe file name become local paths.
const restoredPaths = restore.buildRestoredAvatarPaths(
    { octo: { localFile: "octo.png" }, escape: { localFile: "../escape.png" } },
    "/cache",
    "avatars"
);
assert.deepEqual(clean(restoredPaths), { octo: "file:///cache/avatars/octo.png" });
assert.deepEqual(clean(restore.buildRestoredAvatarPaths(undefined, "/cache", "avatars")), {});

// On first load the validator output removes invalid files, keeps the rest and asks for their downloads.
const validationPaths = { octo: "file:///cache/avatars/octo.png", broken: "file:///cache/avatars/broken.png" };
const firstLoad = clean(restore.planAvatarValidation("broken\n\nunknown\n", true, validationPaths, {}));
assert.deepEqual(firstLoad.nextPaths, { octo: "file:///cache/avatars/octo.png" });
assert.deepEqual(firstLoad.redownloadLogins, ["broken"]);
assert.equal(firstLoad.changed, true);

// On a refresh only the invalid files that are currently known are dropped and requested again.
const refreshed = clean(
    restore.planAvatarValidation(" octo \n", false, {}, { octo: "file:///a.png", other: "file:///b.png" })
);
assert.deepEqual(refreshed.nextPaths, { other: "file:///b.png" });
assert.deepEqual(refreshed.redownloadLogins, ["octo"]);
assert.equal(refreshed.changed, true);
const untouched = clean(restore.planAvatarValidation("", false, {}, { octo: "file:///a.png" }));
assert.deepEqual(untouched.nextPaths, { octo: "file:///a.png" });
assert.equal(untouched.changed, false);

// Repairs point owners and authors at their validated local paths, and only where the URL differs.
const messages = [
    { repositoryOwnerLogin: "octo", repositoryOwnerAvatarUrl: "https://remote/octo.png" },
    { repositoryOwnerLogin: "octo", repositoryOwnerAvatarUrl: "file:///cache/avatars/octo.png" },
    null
];
const authorsByThread = {
    1: [{ login: " octo ", avatarUrl: "https://remote/octo.png" }, null],
    2: [{ login: "stranger", avatarUrl: "https://remote/stranger.png" }]
};
const repairs = clean(
    restore.planResourceUrlRepairs(messages, authorsByThread, { octo: "file:///cache/avatars/octo.png" })
);
assert.deepEqual(repairs.messageRepairs, [{ index: 0, avatarUrl: "file:///cache/avatars/octo.png" }]);
assert.deepEqual(repairs.authorRepairs, [{ threadId: "1", index: 0, avatarUrl: "file:///cache/avatars/octo.png" }]);
assert.deepEqual(clean(restore.planResourceUrlRepairs(null, null, {})), { messageRepairs: [], authorRepairs: [] });

// A login named like an inherited member is not mistaken for a validated path or an invalid login.
const inheritedRepairs = clean(
    restore.planResourceUrlRepairs(
        [{ repositoryOwnerLogin: "constructor", repositoryOwnerAvatarUrl: "https://remote/c.png" }],
        { 1: [{ login: "constructor", avatarUrl: "https://remote/c.png" }] },
        {}
    )
);
assert.deepEqual(inheritedRepairs, { messageRepairs: [], authorRepairs: [] });
const inheritedValidation = clean(
    restore.planAvatarValidation("", true, { constructor: "file:///cache/avatars/constructor.png" }, {})
);
assert.deepEqual(inheritedValidation.nextPaths, { constructor: "file:///cache/avatars/constructor.png" });

// The parser request carries the sequence, text and expected version.
const PARSE_CACHE_SEQUENCE = 3;
assert.deepEqual(clean(restore.buildParseCacheRequest(PARSE_CACHE_SEQUENCE, "{}", 1)), {
    action: "parseCache",
    seq: PARSE_CACHE_SEQUENCE,
    text: "{}",
    expectedVersion: 1
});

// The backup path is the cache file path plus the backup time.
const DAMAGED_CACHE_BACKUP_TIME = 1234;
assert.equal(
    restore.buildDamagedCacheBackupPath("/cache/objects/cache.json", DAMAGED_CACHE_BACKUP_TIME),
    `/cache/objects/cache.json.damaged-${DAMAGED_CACHE_BACKUP_TIME}`
);

// A successful backup keeps the message and reports the file as preserved; a failed one disables writes.
const succeeded = clean(restore.describeDamagedCacheBackup(0, "Old data.", "/cache/objects/cache.json.damaged-1"));
assert.equal(succeeded.succeeded, true);
assert.equal(succeeded.message, "Old data. The original file was preserved as /cache/objects/cache.json.damaged-1");
const failed = clean(restore.describeDamagedCacheBackup(1, "Old data.", "/unused"));
assert.equal(failed.succeeded, false);
assert.equal(
    failed.message,
    "Old data. The original cache could not be backed up; cache writes are disabled until it is cleared."
);

console.log("CacheRestore tests passed");
