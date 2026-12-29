// CacheSerialization.js - QML adapter for the pure cache format used by background workers.

.pragma library
.import "./CacheFormat.js" as CacheFormat
.import "../Contracts/PluginError.js" as PluginError
.import "../Helpers/PluginJsConstants.js" as PluginJsConstants

var _format = CacheFormat.createFormat(PluginError);

// Return a fresh payload with defaults for every persisted cache field.
function emptyPayload() {
    return _format.emptyPayload();
}

// Validate and migrate persisted data through the shared cache-format decoder.
function decodePayload(value, expectedVersion) {
    return _format.decodePayload(value, expectedVersion);
}

// Resolve an avatar record to a local URL through the shared filename checks.
function avatarLocalUrl(value, cacheDir, avatarSubdirectory) {
    return _format.avatarLocalUrl(value, cacheDir, avatarSubdirectory, PluginJsConstants.localFileUrlPrefix);
}

// Serialize only the fields declared by the current cache format.
function serializePayload(value) {
    return _format.serializePayload(value);
}
