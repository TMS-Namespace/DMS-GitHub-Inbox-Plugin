// CacheCommands.js - builds shell argument arrays for the cache scripts that the cache service starts.

.pragma library

.import "../PluginJsConstants.js" as PluginJsConstants

// Build a command that reports missing avatars and deletes avatar files that are not images.
function buildAvatarValidationCommand(scriptPath, avatarPaths) {
    return [PluginJsConstants.shellInterpreter, scriptPath].concat(avatarPaths || []);
}

// Build a command to empty the cache root and recreate its object and avatar directories.
function buildCacheResetCommand(scriptPath, cacheDirectory, objectsDirectory, avatarsDirectory) {
    return [PluginJsConstants.shellInterpreter, scriptPath, cacheDirectory, objectsDirectory, avatarsDirectory];
}

// Build a command that resolves the named cache root under XDG_CACHE_HOME, falling back to HOME/.cache.
function buildCacheRootResolveCommand(scriptPath, cacheRootName) {
    return [PluginJsConstants.shellInterpreter, scriptPath, cacheRootName];
}
