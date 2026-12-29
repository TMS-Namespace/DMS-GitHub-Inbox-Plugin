// PluginCache.qml - Disk-backed cache for messages, authors, and avatar metadata
//
// Stores serialized object state and avatar files under the plugin cache root.
// Default layout:
//   ~/.cache/dms-github-inbox-plugin/objects/cache.json
//   ~/.cache/dms-github-inbox-plugin/avatars/<login>.png
// Metadata saves are debounced; avatar downloads write their own files.
// This service keeps the state, timers, processes and signals. The decisions on plain data are in
// CacheRestore.js, CacheSnapshot.js and CacheStateRules.js.
pragma ComponentBehavior: Bound

import "../.."
import "../../../JS/Helpers/Cache/CacheStateRules.js" as CacheStateRules
import "../../../JS/Storage/CacheRestore.js" as CacheRestore
import "../../../JS/Storage/CacheSerialization.js" as CacheSerialization
import "../../../JS/Storage/CacheSnapshot.js" as CacheSnapshot
import QtQuick

Item {
    // =========================================================================
    //  INTERNAL
    // =========================================================================
    // =========================================================================
    //  PUBLIC API
    // =========================================================================
    // -- Clear ----------------------------------------------------------------
    // -- Avatar resolution ----------------------------------------------------
    // -- Pruning --------------------------------------------------------------
    // -- Authors --------------------------------------------------------------
    // -- Inbox Messages -------------------------------------------------------

    id: cache

    property bool _avatarValidationDuringInit: false
    property int _cacheParseSeq: 0
    property int _cacheWriteSeq: 0
    property bool _clearCacheDuringInitialize: false
    property bool _clearCachePending: false
    // -- Initialization / worker state ---------------------------------------
    property bool _initializing: false
    property var _pendingAuthorFetchedAt: ({
    })
    property var _pendingAvatarLocalPaths: ({
    })
    property var _pendingAvatarValidation: []
    property var _pendingAvatarValidationPaths: ({
    })
    property var _pendingChangedAuthors: ({
    })
    property bool _preserveDamagedCache: false
    property var avatarLocalPaths: ({
    }) // login -> "file:///abs/path.png"
    readonly property string cacheAvatarsDir: cacheDir ? (cacheDir + "/" + PluginConstants.cacheAvatarsSubdirectory) : ""
    // -- Configuration --------------------------------------------------------
    property string cacheDir: ""
    readonly property string cacheFilePath: cacheObjectsDir ? (cacheObjectsDir + "/" + PluginConstants.cacheFileName) : ""
    readonly property string cacheObjectsDir: cacheDir ? (cacheDir + "/" + PluginConstants.cacheObjectsSubdirectory) : ""
    property bool cacheWorkerEnabled: true
    readonly property var cacheWorkerObject: cacheStorage.workerObject
    property var cachedAuthorFetchedAt: ({
    })
    property var cachedAuthorsByThread: ({
    })
    // -- Exposed cached state -------------------------------------------------
    property var cachedMessages: []
    property int cachedPollIntervalMs: 0
    property real cachedTimestamp: 0
    property bool initialized: false
    property int pollIntervalMs: 0
    property var providerApi: null

    signal avatarDownloadFinished(string login, string localUrl, int generation, bool success)
    signal avatarDownloadsRequested(var items)
    signal cacheFailure(string message)
    signal cacheReady()

    // Decode restored cache fields and validate avatar files before publishing cache readiness.
    function _applyParsedCache(data) {
        let profileStart = Date.now();
        PluginLogger.debug("PluginCache", "_applyParsedCache --- start");
        let payload = CacheSerialization.decodePayload(data, PluginConstants.cacheFormatVersion);
        cachePayloadModel.version = payload.version;
        cachePayloadModel.lastFetched = payload.lastFetched;
        cachePayloadModel.pollIntervalMs = payload.pollIntervalMs;
        cachePayloadModel.notifications = payload.notifications;
        cachePayloadModel.authorsByThread = payload.authorsByThread;
        cachePayloadModel.authorFetchedAt = payload.authorFetchedAt;
        cachePayloadModel.avatarMap = payload.avatarMap;
        cachedMessages = cachePayloadModel.notifications || [];
        cachedAuthorsByThread = cachePayloadModel.authorsByThread || ({
        });
        cachedAuthorFetchedAt = cachePayloadModel.authorFetchedAt || ({
        });
        cachedTimestamp = cachePayloadModel.lastFetched || 0;
        cachedPollIntervalMs = cachePayloadModel.pollIntervalMs;
        // Rebuild avatar local path map, validating files still exist on disk
        let paths = CacheRestore.buildRestoredAvatarPaths(cachePayloadModel.avatarMap, cacheDir, PluginConstants.cacheAvatarsSubdirectory);
        // Validate before exposing local file:// URLs to the view. Old cache
        // entries may be HTML/JSON error bodies saved as .png, which causes
        // repeated QML Image decoder warnings and UI stalls.
        _pendingAvatarValidation = Object.keys(paths);
        _pendingAvatarValidationPaths = paths;
        if (_pendingAvatarValidation.length > 0) {
            _avatarValidationDuringInit = true;
            _validateAvatarFiles();
            PluginLogger.profile("PluginCache", "_applyParsedCache", Date.now() - profileStart, "msgs=" + cachedMessages.length + " authors=" + Object.keys(cachedAuthorsByThread).length + " avatarsPendingValidation=" + _pendingAvatarValidation.length);
            return ;
        }
        let normalized = _normalizeCachedResourceUrls(paths);
        avatarLocalPaths = paths;
        if (normalized)
            _queueSave();

        PluginLogger.debug("PluginCache", "_applyParsedCache --- end, msgs=" + cachedMessages.length + " avatars=" + Object.keys(paths).length);
        PluginLogger.profile("PluginCache", "_applyParsedCache", Date.now() - profileStart, "msgs=" + cachedMessages.length + " authors=" + Object.keys(cachedAuthorsByThread).length + " avatars=" + Object.keys(paths).length);
        initialized = true;
        cacheReady();
    }

    // Preserve unreadable or incompatible cache data before a fresh fetch can
    // schedule a write to the active cache path.
    function _backupDamagedCache(message) {
        _preserveDamagedCache = true;
        let backupPath = CacheRestore.buildDamagedCacheBackupPath(cacheFilePath, Date.now());
        cacheStorage.backupDamagedCache(message, backupPath);
    }

    // Create the cache's object and avatar directories before reading persisted state.
    function _createDirs() {
        PluginLogger.debug("PluginCache", "_createDirs --- spawning mkdir -p");
        cacheStorage.createDirectories();
    }

    // Merge staged author records, fetch markers and avatar paths, optionally scheduling a save.
    function _flushPendingMetadata(queueSaveAfterFlush) {
        let profileStart = Date.now();
        let pendingAuthors = _pendingChangedAuthors || ({
        });
        let pendingFetchedAt = _pendingAuthorFetchedAt || ({
        });
        let pendingAvatars = _pendingAvatarLocalPaths || ({
        });
        let merge = CacheStateRules.planStagedMerge(pendingAuthors, pendingFetchedAt, pendingAvatars, avatarLocalPaths);
        if (!merge.hasChanges)
            return false;

        for (let authorThreadId in merge.authorWrites) cachedAuthorsByThread[authorThreadId] = merge.authorWrites[authorThreadId]
        for (let fetchedThreadId in merge.fetchTimeWrites) cachedAuthorFetchedAt[fetchedThreadId] = merge.fetchTimeWrites[fetchedThreadId]
        for (let deleteIndex = 0; deleteIndex < merge.fetchTimeDeletes.length; deleteIndex++) delete cachedAuthorFetchedAt[merge.fetchTimeDeletes[deleteIndex]]
        for (let avatarLogin in merge.avatarWrites) avatarLocalPaths[avatarLogin] = merge.avatarWrites[avatarLogin]
        _pendingChangedAuthors = ({
        });
        _pendingAuthorFetchedAt = ({
        });
        _pendingAvatarLocalPaths = ({
        });
        if (queueSaveAfterFlush)
            _queueSave();

        PluginLogger.profile("PluginCache", "_flushPendingMetadata", Date.now() - profileStart, "authors=" + Object.keys(pendingAuthors).length + " fetchedAt=" + Object.keys(pendingFetchedAt).length + " avatars=" + Object.keys(pendingAvatars).length);
        return true;
    }

    // Replace restored remote avatar URLs with validated local paths matched by login, applying the planned repairs in place.
    // Returns true when at least one message or author record changed.
    function _normalizeCachedResourceUrls(localPaths) {
        let repairs = CacheRestore.planResourceUrlRepairs(cachedMessages, cachedAuthorsByThread, localPaths);
        for (let messageRepairIndex = 0; messageRepairIndex < repairs.messageRepairs.length; messageRepairIndex++) {
            let messageRepair = repairs.messageRepairs[messageRepairIndex];
            cachedMessages[messageRepair.index].repositoryOwnerAvatarUrl = messageRepair.avatarUrl;
        }
        for (let authorRepairIndex = 0; authorRepairIndex < repairs.authorRepairs.length; authorRepairIndex++) {
            let authorRepair = repairs.authorRepairs[authorRepairIndex];
            cachedAuthorsByThread[authorRepair.threadId][authorRepair.index].avatarUrl = authorRepair.avatarUrl;
        }
        return repairs.messageRepairs.length + repairs.authorRepairs.length > 0;
    }

    // Drop invalid avatar paths, request replacements and finish initialization after validation.
    function _onAvatarValidationDone(output) {
        let initializing = _avatarValidationDuringInit;
        let validationPaths = _pendingAvatarValidationPaths || ({
        });
        _avatarValidationDuringInit = false;
        _pendingAvatarValidationPaths = ({
        });
        let plan = CacheRestore.planAvatarValidation(output, initializing, validationPaths, avatarLocalPaths);
        for (let loginIndex = 0; loginIndex < plan.redownloadLogins.length; loginIndex++) PluginLogger.debug("PluginCache", "avatar file missing or invalid on disk, re-queuing download: " + plan.redownloadLogins[loginIndex])
        let normalized = initializing ? _normalizeCachedResourceUrls(plan.nextPaths) : false;
        if (plan.changed || initializing || normalized) {
            avatarLocalPaths = plan.nextPaths;
            _queueSave();
            if (plan.redownloadLogins.length > 0) {
                let redownloads = [];
                for (let redownloadIndex = 0; redownloadIndex < plan.redownloadLogins.length; redownloadIndex++) {
                    let redownloadLogin = plan.redownloadLogins[redownloadIndex];
                    redownloads.push({
                        "login": redownloadLogin,
                        "remoteUrl": cache.providerApi ? cache.providerApi.buildAccountAvatarUrl(redownloadLogin) : ""
                    });
                }
                avatarDownloadsRequested(redownloads);
            }
        }
        if (initializing) {
            PluginLogger.debug("PluginCache", "_applyParsedCache --- end, msgs=" + cachedMessages.length + " avatars=" + Object.keys(plan.nextPaths).length);
            initialized = true;
            cacheReady();
        }
    }

    // Send cache text to the parser worker with a sequence number to reject stale results.
    function _onCacheFileRead(text) {
        PluginLogger.debug("PluginCache", "_onCacheFileRead --- dispatching JSON parse to worker, len=" + text.length);
        _cacheParseSeq = _cacheParseSeq + 1;
        if (!cache.cacheWorkerObject) {
            cache.cacheFailure("Cache processing is unavailable.");
            return ;
        }
        cache.cacheWorkerObject.sendMessage(CacheRestore.buildParseCacheRequest(_cacheParseSeq, text, PluginConstants.cacheFormatVersion));
    }

    // Finish first-run initialization when there is no cache file to restore.
    function _onCacheFileReadFailed() {
        PluginLogger.debug("PluginCache", "_onCacheFileReadFailed --- file does not exist or is empty (first run)");
        initialized = true;
        cacheReady();
    }

    // Report cache-reset failures and disable writes when the reset command did not succeed.
    function _onClearCacheDone(exitCode, duringInitialize) {
        PluginLogger.debug("PluginCache", "_onClearCacheDone --- exitCode=" + exitCode + " duringInitialize=" + duringInitialize);
        _clearCacheDuringInitialize = false;
        if (exitCode !== 0) {
            PluginLogger.error("cache", "Failed to clear the cache directory (exit code " + exitCode + ")");
            _preserveDamagedCache = true;
            cacheFailure("The cache could not be cleared. Existing files have been preserved and cache writes are disabled.");
        } else {
            _preserveDamagedCache = false;
        }
        if (duringInitialize) {
            _initializing = false;
            initialized = true;
            cacheReady();
        }
    }

    // Report the damaged-cache backup result and allow recovery writes only if it succeeded.
    function _onDamagedCacheBackupDone(exitCode, message, backupPath) {
        let outcome = CacheRestore.describeDamagedCacheBackup(exitCode, message, backupPath);
        _preserveDamagedCache = !outcome.succeeded;
        PluginLogger.error("cache", outcome.succeeded ? "Damaged cache was preserved before recovery" : "Damaged cache backup failed; cache writes are disabled");
        cacheFailure(outcome.message);
        initialized = true;
        cacheReady();
    }

    // Read or clear the cache after directory creation, reporting initialization failures.
    function _onDirReady(success) {
        PluginLogger.debug("PluginCache", "_onDirReady --- success=" + success);
        if (!success) {
            PluginLogger.error("cache", "Failed to create the cache directory");
            initialized = true;
            cacheReady();
            return ;
        }
        if (_clearCachePending) {
            clearCache();
            return ;
        }
        // Read existing cache file via Process (FileView.reload is unreliable)
        PluginLogger.debug("PluginCache", "_onDirReady --- reading cache via cat");
        cacheStorage.readCacheFile();
    }

    // Accept the resolved cache root, or use the fallback path, then create its directories.
    function _onDirResolved(resolvedPath) {
        PluginLogger.debug("PluginCache", "_onDirResolved --- cache path resolved=" + Boolean(resolvedPath));
        if (!resolvedPath) {
            PluginLogger.error("cache", "Could not resolve cache directory; using fallback");
            resolvedPath = PluginConstants.cacheFallbackDirPath;
        }
        cacheDir = resolvedPath;
        PluginLogger.debug("PluginCache", "_onDirResolved --- cache directory set");
        _createDirs();
    }

    // Restart the save debounce so rapid metadata changes share one disk write.
    function _queueSave() {
        saveDebounce.restart();
    }

    /// Check which cached avatar files exist and are actually images.
    /// Missing or invalid files are removed from avatarLocalPaths so they get
    /// re-downloaded instead of repeatedly forcing QML Image decode failures.
    function _validateAvatarFiles() {
        let logins = _pendingAvatarValidation;
        _pendingAvatarValidation = [];
        if (logins.length === 0 || !cacheDir)
            return ;

        cacheStorage.validateAvatarFiles(logins);
    }

    // Flush staged metadata and send a current-format snapshot to the serialization worker.
    function _writeToDisk() {
        let profileStart = Date.now();
        if (!cacheDir || !initialized || _preserveDamagedCache)
            return ;

        _flushPendingMetadata(false);
        let avatarMap = CacheSnapshot.buildAvatarFileMap(avatarLocalPaths);
        cachePayloadModel.version = PluginConstants.cacheFormatVersion;
        cachePayloadModel.lastFetched = cachedTimestamp;
        cachePayloadModel.pollIntervalMs = pollIntervalMs;
        cachePayloadModel.notifications = cachedMessages;
        cachePayloadModel.authorsByThread = cachedAuthorsByThread;
        cachePayloadModel.authorFetchedAt = cachedAuthorFetchedAt;
        cachePayloadModel.avatarMap = avatarMap;
        _cacheWriteSeq = _cacheWriteSeq + 1;
        if (!cache.cacheWorkerObject) {
            cache.cacheFailure("Cache processing is unavailable.");
            return ;
        }
        cache.cacheWorkerObject.sendMessage(CacheSnapshot.buildStringifyCacheRequest(_cacheWriteSeq, CacheSerialization.serializePayload(cachePayloadModel)));
        PluginLogger.profile("PluginCache", "_writeToDisk.preparePayload", Date.now() - profileStart, "msgs=" + cachedMessages.length + " authors=" + Object.keys(cachedAuthorsByThread).length + " avatars=" + Object.keys(avatarMap).length);
    }

    // Replace the full cached author map and schedule persistence.
    function bulkUpdateAuthors(authorsMap) {
        cachedAuthorsByThread = authorsMap || ({
        });
        _queueSave();
    }

    // Clear in-memory cache state and run the disk reset once the cache root is available.
    function clearCache() {
        metadataFlushTimer.stop();
        saveDebounce.stop();
        _pendingChangedAuthors = ({
        });
        _pendingAuthorFetchedAt = ({
        });
        _pendingAvatarLocalPaths = ({
        });
        cachedMessages = [];
        cachedAuthorsByThread = ({
        });
        cachedAuthorFetchedAt = ({
        });
        avatarLocalPaths = ({
        });
        cachedTimestamp = 0;
        if (!cacheDir) {
            _clearCachePending = true;
            return ;
        }
        _clearCachePending = false;
        _clearCacheDuringInitialize = _initializing && !initialized;
        cacheStorage.clearCache(_clearCacheDuringInitialize);
    }

    // Validate an avatar destination and start its bounded Dux download with the caller's generation.
    function downloadAvatar(login, remoteUrl, generation) {
        let normalizedLogin = String(login || "");
        let normalizedUrl = String(remoteUrl || "");
        if (!cache.initialized || !cache.providerApi || !cache.providerApi.isSafeLogin(normalizedLogin) || !cache.providerApi.isAllowedAvatarUrl(normalizedUrl)) {
            avatarDownloadFinished(normalizedLogin, "", generation, false);
            return ;
        }
        cacheStorage.downloadAvatar(normalizedLogin, normalizedUrl, generation, cache.providerApi);
    }

    // Prefer a staged author-fetch marker over the persisted marker for this thread.
    function getAuthorFetchedAt(threadId) {
        return CacheStateRules.chooseFetchTime(threadId, _pendingAuthorFetchedAt, cachedAuthorFetchedAt);
    }

    // Return cached authors for this thread, or an empty list when absent.
    function getCachedAuthors(threadId) {
        return cachedAuthorsByThread[threadId] || [];
    }

    // Include newly staged avatar paths when checking local availability.
    function hasLocalAvatar(login) {
        return CacheStateRules.hasAvatarPath(avatarLocalPaths, _pendingAvatarLocalPaths, login);
    }

    // Resolve storage before exposing restored data or accepting background cache work.
    function initialize() {
        if (_initializing || initialized)
            return ;

        _initializing = true;
        PluginLogger.debug("PluginCache", "initialize --- start");
        if (cacheDir) {
            _createDirs();
            return ;
        }
        // Determine default cache dir from environment
        cacheStorage.resolveDirectory();
    }

    // Expose whether cache metadata exists; scheduling validates its timestamp separately.
    function isFresh() {
        return cachedTimestamp !== 0;
    }

    // Retain author records and fetch markers only for the supplied thread IDs; leave avatars intact.
    function pruneToThreads(keepIds) {
        cachedAuthorsByThread = CacheStateRules.retainThreadEntries(cachedAuthorsByThread, keepIds);
        cachedAuthorFetchedAt = CacheStateRules.retainThreadEntries(cachedAuthorFetchedAt, keepIds);
        _queueSave();
    }

    // Prefer a staged or saved local avatar path, otherwise keep the supplied remote URL.
    function resolveAvatarUrl(remoteUrl, login) {
        return CacheStateRules.chooseAvatarUrl(remoteUrl, login, _pendingAvatarLocalPaths, avatarLocalPaths);
    }

    // Stage the thread's author-fetch marker for the next metadata flush.
    function updateAuthorFetchedAt(threadId, updatedAt) {
        if (!threadId)
            return ;

        _pendingAuthorFetchedAt = CacheStateRules.withStagedFetchTime(_pendingAuthorFetchedAt, threadId, updatedAt);
        metadataFlushTimer.restart();
    }

    // Replace changed author arrays while preserving unrelated thread records.
    function updateAuthors(threadId, authors) {
        cachedAuthorsByThread = CacheStateRules.copyWithEntry(cachedAuthorsByThread, threadId, authors || []);
        _queueSave();
    }

    // Stage a changed local avatar path without requeuing identical values.
    function updateAvatarLocalPath(login, localUrl) {
        if (!CacheStateRules.isAvatarPathStageNeeded(avatarLocalPaths, _pendingAvatarLocalPaths, login, localUrl))
            return ;

        _pendingAvatarLocalPaths = CacheStateRules.copyWithEntry(_pendingAvatarLocalPaths, login, localUrl);
        metadataFlushTimer.restart();
    }

    // Replace the complete local avatar-path map and schedule persistence.
    function updateAvatarLocalPaths(paths) {
        avatarLocalPaths = paths || ({
        });
        _queueSave();
    }

    // Stage changed author lists by thread for a batched metadata flush.
    function updateChangedAuthors(changedAuthorsByThread) {
        if (!changedAuthorsByThread)
            return ;

        let staged = CacheStateRules.stageChangedAuthors(_pendingChangedAuthors, changedAuthorsByThread);
        if (!staged.changed)
            return ;

        _pendingChangedAuthors = staged.nextPending;
        metadataFlushTimer.restart();
    }

    // Publish a new message snapshot without treating local edits as successful remote refreshes.
    function updateMessages(items, fetchedAt) {
        cachedMessages = items || [];
        // Local read/done/avatar edits must not pretend a remote refresh succeeded.
        if (CacheStateRules.isUsableFetchTime(fetchedAt))
            cachedTimestamp = fetchedAt;

        _queueSave();
    }

    visible: false

    Timer {
        id: saveDebounce

        interval: PluginConstants.cacheSaveDebounceMs
        onTriggered: cache._writeToDisk()
    }

    CachePayload {
        id: cachePayloadModel
    }

    Timer {
        id: metadataFlushTimer

        interval: PluginConstants.cacheMetadataFlushIntervalMs
        repeat: false
        onTriggered: cache._flushPendingMetadata(true)
    }

    CacheStorageService {
        id: cacheStorage

        avatarsDirectory: cache.cacheAvatarsDir
        cacheDirectory: cache.cacheDir
        cacheFilePath: cache.cacheFilePath
        objectsDirectory: cache.cacheObjectsDir
        workerEnabled: cache.cacheWorkerEnabled
        onAvatarDownloadFinished: (login, localUrl, generation, success) => {
            return cache.avatarDownloadFinished(login, localUrl, generation, success);
        }
        onAvatarValidationFinished: (output) => {
            return cache._onAvatarValidationDone(output);
        }
        onBackupFinished: (exitCode, message, backupPath) => {
            return cache._onDamagedCacheBackupDone(exitCode, message, backupPath);
        }
        onCacheFileMissing: cache._onCacheFileReadFailed()
        onCacheFileRead: (text) => {
            return cache._onCacheFileRead(text);
        }
        onCacheFileReadFailed: (details) => {
            return cache._backupDamagedCache("The saved cache could not be read: " + details);
        }
        onClearFinished: (exitCode, duringInitialize) => {
            return cache._onClearCacheDone(exitCode, duringInitialize);
        }
        onDirectoryReady: (success) => {
            return cache._onDirReady(success);
        }
        onDirectoryResolved: (path) => {
            return cache._onDirResolved(path);
        }
        onSaveFailed: cache.cacheFailure("The inbox cache could not be saved. Check available disk space and file permissions.")
        onWorkerMessage: (message) => {
            if (message.action === "cacheError") {
                if (message.failure)
                    PluginLogger.error("cache worker", message.failure.details);

                if (message.operation === "parseCache" && message.seq === cache._cacheParseSeq) {
                    cache._preserveDamagedCache = true;
                    cache._backupDamagedCache(message.error);
                } else if (message.operation === "stringifyCache" && message.seq === cache._cacheWriteSeq) {
                    PluginLogger.error("cache", message.error);
                    cache.cacheFailure(message.error);
                }
                return ;
            }
            if (message.action === "cacheParsed") {
                if (message.seq !== cache._cacheParseSeq)
                    return ;

                if (!message.data || message.data.version !== PluginConstants.cacheFormatVersion) {
                    cache._preserveDamagedCache = true;
                    cache._backupDamagedCache("The saved cache uses an unsupported format.");
                    return ;
                }
                cache._applyParsedCache(message.data);
                return ;
            }
            if (message.action === "cacheStringified" && message.seq === cache._cacheWriteSeq)
                cacheStorage.writeCacheText(message.text || "{}");

        }
    }

}
