// CacheSnapshot.js - pure builders for the cache data written to disk: the avatar file map and the worker requests that serialize it.
// Plain data in, plain data out. The cache service owns the payload fields, the sequence numbers and the worker calls.

.pragma library

// Map each cached avatar login to the file name it is saved under in the avatars folder.
function buildAvatarFileMap(avatarLocalPaths) {
    let fileMap = {};
    for (let login in avatarLocalPaths) {
        fileMap[login] = {
            localFile: login + ".png"
        };
    }
    return fileMap;
}

// Build the worker request that serializes a payload snapshot, tagged with a sequence number.
function buildStringifyCacheRequest(sequence, payload) {
    return {
        action: "stringifyCache",
        seq: sequence,
        payload: payload
    };
}
