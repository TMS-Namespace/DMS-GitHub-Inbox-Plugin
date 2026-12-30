// PluginConstants.qml - the plugin's shared constants singleton, exported as PluginConstants in qmldir.
// Shared UI, cache, request and diagnostic settings for QML components.
//
// Pure JavaScript modules and worker scripts declare values they need outside QML.
//
// Import the plugin module and access the singleton, for example PluginConstants.defaultTitleLines.
pragma Singleton
pragma ComponentBehavior: Bound

import "../../JS/Helpers/PluginJsConstants.js" as PluginJsConstants
import QtQuick

QtObject {
    // =========================================================================
    // Shared Values From The JavaScript Helpers Module
    // =========================================================================
    /// Prefix that turns a local file path into a file:// URL for QML image and process code.
    readonly property string localFileUrlPrefix: PluginJsConstants.localFileUrlPrefix
    /// Program that runs the plugin's helper shell scripts, such as the cache and dependency commands.
    readonly property string shellInterpreter: PluginJsConstants.shellInterpreter
    /// Label shown in place of a repository name when a message has none.
    readonly property string unknownRepositoryLabel: PluginJsConstants.unknownRepositoryLabel
    // =========================================================================
    // Plugin Identity
    // =========================================================================
    /// The DMS layer-namespace / plugin-ID registered with PluginComponent and
    /// PluginSettings.  Must match the value in plugin.json.
    readonly property string pluginNamespaceId: "githubInbox"
    // =========================================================================
    // Internal State Keys
    // =========================================================================
    /// Object key used to store the fall-through expand/collapse default inside
    /// the expandedReposState map.
    readonly property string expandedStateDefaultKey: "__defaultExpanded"
    // =========================================================================
    // Error Reporting
    // =========================================================================
    /// Name of the error scope that reports inbox fetch and mutation failures.
    readonly property string errorScopeInbox: "inbox"
    /// Text shown when the inbox has no token yet; the provider's own setup text replaces it when declared.
    readonly property string missingTokenMessage: "Set your token in Settings"
    // =========================================================================
    // Secret Store
    // =========================================================================
    /// Attribute name that marks the secret-service entry as belonging to this plugin's application.
    readonly property string secretAttributeApp: "app"
    /// Attribute name that identifies the stored credential inside the secret-service entry.
    readonly property string secretAttributeKey: "key"
    /// Text shown when the desktop secret service cannot be reached and no detail is available.
    readonly property string secretServiceUnavailableMessage: "Secret Service is unavailable."
    // =========================================================================
    // Settings - Default Values
    // =========================================================================
    /// Whether desktop notifications for new inbox messages are enabled by
    /// default (before the user toggles them off in settings).
    readonly property bool defaultEnableNotifications: true
    /// Default maximum number of inbox messages shown per repository group.
    readonly property int defaultGroupItemLimit: 10
    /// Default popup height expressed in message-row "height units".
    readonly property int defaultPopupHeightUnits: 15
    /// Default maximum number of lines rendered for an inbox message title.
    readonly property int defaultTitleLines: 2
    // =========================================================================
    // Settings - Minimum / Maximum Bounds
    // =========================================================================
    /// Maximum allowed value for the group item limit setting.
    readonly property int maxGroupItemLimit: 25
    /// Maximum allowed value for the popup height units setting.
    readonly property int maxPopupHeightUnits: 40
    /// Maximum allowed value for the title lines setting.
    readonly property int maxTitleLines: 6
    /// Minimum allowed value for the number of inbox pages fetched per refresh.
    readonly property int minFetchPageLimit: 1
    /// Minimum allowed value for the group item limit setting.
    readonly property int minGroupItemLimit: 1
    /// Minimum allowed value for the popup height units setting.
    readonly property int minPopupHeightUnits: 5
    /// Minimum allowed value for the title lines setting.
    readonly property int minTitleLines: 1
    // =========================================================================
    // Automation - Default Values And Bounds
    // =========================================================================
    /// Whether auto-marking is on before the user turns it on in settings; it is off by default.
    readonly property bool defaultAutoMarkEnabled: false
    /// Whether the report of the messages that auto-marking took is shown as a notification, on by default.
    readonly property bool defaultAutoMarkReportEnabled: true
    /// Whether the age condition, which triggers a repository with an old message, is on by default.
    readonly property bool defaultAutoMarkTriggerAgeEnabled: true
    /// Default age in days after which a message is old enough to trigger its repository.
    readonly property int defaultAutoMarkTriggerAgeDays: 5
    /// Smallest age in days that the age condition accepts.
    readonly property int minAutoMarkTriggerAgeDays: 1
    /// Largest age in days that the age condition accepts.
    readonly property int maxAutoMarkTriggerAgeDays: 300
    /// Whether the count condition, which triggers a repository with many messages, is on by default.
    readonly property bool defaultAutoMarkTriggerCountEnabled: true
    /// Default number of messages in one repository above which the repository is triggered.
    readonly property int defaultAutoMarkTriggerCountAbove: 10
    /// Smallest message count that the count condition accepts.
    readonly property int minAutoMarkTriggerCountAbove: 3
    /// Largest message count that the count condition accepts.
    readonly property int maxAutoMarkTriggerCountAbove: 50
    /// Whether the age option, which marks the messages of a triggered repository older than a number of days, is on by default.
    readonly property bool defaultAutoMarkScopeAgeEnabled: true
    /// Default age in days after which a message of a triggered repository is marked.
    readonly property int defaultAutoMarkScopeAgeDays: 5
    /// Smallest age in days that the age option accepts.
    readonly property int minAutoMarkScopeAgeDays: 1
    /// Largest age in days that the action's age option accepts.
    readonly property int maxAutoMarkScopeAgeDays: 60
    /// Whether the first option, which marks the messages after the first ones, is on by default.
    readonly property bool defaultAutoMarkScopeFirstEnabled: true
    /// Default number of messages, counted from the newest, that a triggered repository keeps unmarked under the first option.
    readonly property int defaultAutoMarkScopeFirstCount: 5
    /// Smallest number of first messages that the first option accepts.
    readonly property int minAutoMarkScopeFirstCount: 1
    /// Largest number of first messages that the first option accepts.
    readonly property int maxAutoMarkScopeFirstCount: 60
    // =========================================================================
    // API Request Sizing
    // =========================================================================
    /// Maximum notification threads whose extra author metadata is prefetched
    /// automatically during one refresh. The automatic path fetches only the
    /// lightweight subject object, not large timeline/review expansions.
    readonly property int maxAuthorPrefetchMessagesPerRefresh: 300
    /// Maximum queued author-fetch requests retained at once.
    readonly property int maxAuthorRequestQueueLength: 160
    /// Maximum number of avatar downloads waiting behind active requests.
    readonly property int maxAvatarQueueLength: 500
    /// Concurrent avatar downloads the host runs at once; avatars are static files, so this is host-owned.
    readonly property int maxConcurrentAvatarDownloads: 3
    // =========================================================================
    // Disk Cache
    // =========================================================================
    /// Name of the sub-directory inside the cache directory where avatar image
    /// files are stored.
    readonly property string cacheAvatarsSubdirectory: "avatars"
    /// Fallback cache directory path used when XDG_CACHE_HOME cannot be
    /// resolved at runtime.
    readonly property string cacheFallbackDirPath: "/tmp/dms-github-inbox-plugin"
    /// Name of the JSON metadata file stored inside the cache directory.
    readonly property string cacheFileName: "cache.json"
    /// JSON cache file format version. Bump when structure changes.
    readonly property int cacheFormatVersion: 1
    /// Delay (ms) used to batch author-cache metadata before merging it into
    /// the disk payload.  This avoids one whole-map update per author result.
    readonly property int cacheMetadataFlushIntervalMs: 2000
    /// Sub-directory under the cache root for serialized object/cache metadata.
    readonly property string cacheObjectsSubdirectory: "objects"
    /// Directory name under XDG_CACHE_HOME for every cache artifact owned by
    /// this plugin.
    readonly property string cacheRootDirectoryName: "dms-github-inbox-plugin"
    /// Delay (ms) between the last cache-dirtying operation and the actual
    /// disk write, so that rapid updates get batched into one write.
    readonly property int cacheSaveDebounceMs: 2000
    // =========================================================================
    // Avatar / Image Cache
    // =========================================================================
    /// Maximum number of times a RoundedAvatar retries loading after an error
    /// (e.g. transient network failure after system wakeup).
    readonly property int avatarImageMaxRetries: 3
    /// Base delay (ms) before the first retry; doubled for each subsequent
    /// attempt (exponential back-off).
    readonly property int avatarImageRetryBaseDelayMs: 1500
    /// Rendered resolution (width and height) used for preloaded avatar Image
    /// items.  Kept small to reduce memory and network bandwidth.
    readonly property int avatarPreloadSourceSizePx: 40
    /// Maximum number of entries kept in the background avatar preload list.
    /// Prevents unbounded growth when a user has many distinct authors.
    readonly property int avatarPreloadTotalCacheLimit: 0
    /// Maximum downloaded avatars propagated to live models in one UI tick.
    readonly property int localAvatarPropagationBatchSize: 16
    /// Delay used to batch local-avatar propagation into live QML models after
    /// the provider finishes a background avatar download.
    readonly property int localAvatarPropagationDelayMs: 350
    /// Minimum delay between resource-ready UI notifications. Avatar/author
    /// workers may finish several resources close together; the view consumes
    /// those updates in batches instead of re-rendering for each file.
    readonly property int resourceReadyFlushIntervalMs: 1000
    // =========================================================================
    // Author Avatar & Label
    // =========================================================================
    /// Size of the "person" fallback icon shown when no avatar URL is available.
    readonly property int authorAvatarFallbackIconSizePx: 12
    /// Maximum changed author threads applied to the UI/cache in one batch.
    readonly property int authorMergeFlushBatchSize: 12
    /// Delay used to batch parsed author updates before notifying the UI model.
    /// This prevents one re-render per fetched thread during background refresh.
    readonly property int authorMergeFlushIntervalMs: 2000
    /// Offset from Theme.fontSizeSmall for the author login / display-name label beside the
    /// avatar.
    readonly property int authorNameFontSizeDelta: -2
    /// Minimum pixel width of the author name label to avoid collapsed text.
    readonly property int authorNameMinWidthPx: 28
    /// Delay between author-prefetch batches.
    readonly property int authorPrefetchBatchIntervalMs: 500
    /// Number of inbox messages inspected per author-prefetch timer tick.
    readonly property int authorPrefetchBatchSize: 1
    /// Max recursion depth when walking JSON to extract author objects.
    readonly property int authorWalkMaxDepth: 8
    /// Automatic author enrichment runs in the background and intentionally
    /// avoids large detail endpoints so popup opening does not trigger this work.
    readonly property bool automaticAuthorPrefetchEnabled: true
    /// Delay after inbox messages are applied before starting background
    /// author/avatar enrichment. Keeps startup focused on showing inbox counts
    /// and rows before lower-priority metadata work begins.
    readonly property int backgroundEnrichmentDelayMs: 3500
    // =========================================================================
    // Desktop Notifications
    // =========================================================================
    /// Command that runs the DMS shell, used to send desktop notifications.
    readonly property string desktopShellCommand: "dms"
    /// Subcommand of the DMS shell command that sends a notification.
    readonly property string desktopShellNotifySubcommand: "notify"
    /// Minimum interval between repeated background-refresh error notifications.
    /// Author-lookup failure notifications use the same interval on their own cooldown.
    readonly property int errorNotificationRepeatMs: 600000
    /// Title of the desktop notification sent when a background refresh fails.
    readonly property string refreshFailedNotificationTitle: "GitHub Inbox refresh failed"
    /// Title of the desktop notification sent when author details cannot be loaded.
    readonly property string authorFailedNotificationTitle: "GitHub Inbox author lookup failed"
    /// Body of the desktop notification sent when author details cannot be loaded.
    readonly property string authorFailedNotificationText: "Author details could not be loaded. The provider may be rate limiting requests."
    /// Title of the desktop notification that reports, per repository, the messages auto-marking marked.
    readonly property string autoMarkReportNotificationTitle: "GitHub Inbox auto-marked messages"
    /// Title of the desktop notification sent when auto-marking could not mark every selected message.
    readonly property string autoMarkFailedNotificationTitle: "GitHub Inbox auto-marking failed"
    /// Urgency passed to dms notify -u for the report of marked messages, which needs no attention.
    readonly property string notificationLowUrgency: "low"
    /// Urgency passed to dms notify -u for failures, the same as refresh failures.
    readonly property string notificationNormalUrgency: "normal"
    /// Application name passed to dms notify via the -a flag.
    readonly property string notificationAppName: "GitHub Inbox"
    /// Maximum number of new inbox messages whose title is shown in the
    /// desktop-notification body. Larger batches use a generic message.
    readonly property int notificationDetailedMessageLimit: 2
    /// Notification expiry timeout in milliseconds passed to dms notify -t.
    readonly property int notificationExpireMs: 10000
    // =========================================================================
    // Status Bar Icon
    // =========================================================================
    /// Minimum pixel size of the bar-pill icon regardless of configured icon
    /// size.
    readonly property int barIconMinSizePx: 12
    /// Number of pixels subtracted from the configured icon size to size the
    /// bar-pill icon slightly smaller than surrounding text.
    readonly property int barIconSizeReductionPx: 4
    /// Opacity applied to the provider icon in the bar pill.
    readonly property real iconBarOpacity: 0.74
    // =========================================================================
    // Tooltips
    // =========================================================================
    readonly property string openAuthorWebPageTooltipText: "Open author's web page"
    readonly property string openRepoWebPageTooltipText: "Open repo web page"
    /// Shared instruction for browser links, appended after full text when it is truncated.
    readonly property string openWebPageTooltipText: "Open web page"
    // =========================================================================
    // Inbox Message Row Hover Action Buttons
    // =========================================================================
    /// Keep native action buttons visible against translucent notification cards.
    readonly property real actionButtonBackgroundOpacity: 0.9
    /// Pixel size of the icon glyph inside each action button.
    readonly property int messageActionButtonIconSizePx: 15
    /// Width and height (square) of each individual action button.
    readonly property int messageActionButtonSizePx: 24
    /// Offset from Theme.spacingXS between message action buttons.
    readonly property int messageActionButtonsSpacingDelta: 0
    /// Duration (ms) of the fade-in / fade-out animation for the action-button
    /// row triggered by hovering an inbox message row.
    readonly property int messageActionsFadeDurationMs: 100
    /// Total pixel height of the action-button overlay host item.
    readonly property int messageActionsHostHeightPx: 24
    /// Offset from Theme.spacingXS between the action-button overlay and the
    /// inbox message row border.
    readonly property int messageActionsHostMarginDelta: 0
    /// Total pixel width of the action-button overlay host item that sits in
    /// the bottom-left corner of an inbox message row.
    readonly property int messageActionsHostWidthPx: 48
    // =========================================================================
    // Inbox Message Row Layout
    // =========================================================================
    /// Offset from Theme.spacingXXS between author rows.
    readonly property int messageAuthorColumnItemSpacingDelta: 0
    /// Minimum pixel width of the author-list column to the right of the main
    /// info area.
    readonly property int messageAuthorColumnMinWidthPx: 72
    /// Preferred author avatar diameter and row height, relative to Theme.fontSizeMedium.
    /// Compact cards fit this down to preserve all three avatars and their padding.
    readonly property int messageAuthorRowHeightDelta: 12
    /// Fill opacity of the subject-type icon badge background tint.
    readonly property real messageIconBadgeBackgroundOpacity: 0.4
    /// Height of the rounded-rectangle badge behind the subject-type icon.
    readonly property int messageIconBadgeHeightPx: 24
    /// Offset from Theme.cornerRadius for the subject-type badge.
    readonly property int messageIconBadgeRadiusDelta: 1
    /// Width of the rounded-rectangle badge behind the subject-type icon.
    readonly property int messageIconBadgeWidthPx: 24
    /// Width of the left icon slot that contains the subject-type badge.
    readonly property int messageIconSlotWidthPx: 26
    /// Offset from Theme.spacingXS between title/metadata items.
    readonly property int messageMainInfoColumnSpacingDelta: 2
    /// Absolute minimum pixel width of the title/metadata column so it never
    /// becomes smaller than a comfortable reading width.
    readonly property int messageMainInfoMinWidthPx: 120
    /// Fraction of the row body (0-1) devoted to the title/metadata column.
    readonly property real messageMainInfoWidthRatio: 0.7
    /// Offset from Theme.fontSizeSmall for subject-type, reason, and time labels.
    readonly property int messageMetadataFontSizeDelta: -1
    readonly property real messageMetadataTextOpacity: 0.55
    /// Offset from Theme.spacingM below the author column when calculating
    /// the total row height.
    readonly property int messageRowAuthorColumnPaddingDelta: 2
    /// Width of the border rectangle drawn around each inbox message row card.
    readonly property int messageRowBorderWidthPx: 1
    /// Minimum title/metadata height: Theme.fontSizeMedium * 2 plus this delta.
    readonly property int messageRowContentMinHeightDelta: 12
    /// Minimum row height: Theme.fontSizeMedium * 3 plus this delta, ensuring
    /// tap targets stay large enough on touch displays.
    readonly property int messageRowMinHeightDelta: 30
    /// Offset from Theme.fontSizeMedium added per title line.
    readonly property int messageRowTitleLineHeightDelta: 2
    /// Fill opacity of the background tint applied to unread inbox message rows.
    readonly property real messageRowUnreadBackgroundOpacity: 0.10
    /// Theme-derived opacity for repository/author labels and less prominent card metadata.
    readonly property real messageSecondaryTextOpacity: 0.75
    /// Pixel size of the subject-type icon glyph.
    readonly property int messageSubjectIconSizePx: 17
    // Extra row height for messages in repository groups, which show no repository line of their own.
    readonly property int repositoryGroupMessageExtraHeightPx: 6
    // =========================================================================
    // Popout Window Layout
    // =========================================================================
    /// Nominal pixel width of the popout before the scale factor is applied.
    readonly property int popoutBaseWidthPx: 560
    /// Constant pixel padding added to the estimated content height when
    /// computing the popout window height.
    readonly property int popoutHeightBasePaddingPx: 180
    /// Maximum permitted popout window height in pixels.
    readonly property int popoutMaxHeightPx: 1200
    /// Minimum permitted popout window height in pixels.
    readonly property int popoutMinHeightPx: 260
    /// Pixel height added per notification-title line in the popout height
    /// estimate, allowing taller rows to inflate the window proportionally.
    readonly property int popoutTitleLineHeightContributionPx: 6
    /// Fraction applied to popoutBaseWidthPx to produce the final popout
    /// width, allowing extra whitespace around the panel.
    readonly property real popoutWidthScale: 0.85
    /// Message rows that fill a typical popup. Group cards holding them are
    /// built before the popup is drawn; the rest are built in later frames.
    readonly property int popupFirstScreenRowCount: 12
    // =========================================================================
    // Popout Filter Bar
    // =========================================================================
    /// Retain the compact selector's subdued accent instead of the filled theme default.
    readonly property real filterSelectionOpacity: 0.16
    /// Background fill opacity of the filter bar container rectangle.
    readonly property real popoutFilterBackgroundOpacity: 0.80
    /// Minimum width of a segmented filter button, in multiples of Theme.fontSizeSmall.
    readonly property int popoutFilterSegmentMinWidthFontUnits: 3
    /// Offset from Theme.spacingS above the filter row.
    readonly property int popoutFilterBarVerticalPaddingDelta: -2
    /// Fixed pixel width of the "Participated" filter label.
    readonly property int popoutFilterParticipatedLabelWidthPx: 72
    /// Fixed pixel width of the "Read" filter label.
    readonly property int popoutFilterReadLabelWidthPx: 34
    /// Height of each segmented filter control (Read / Participation).
    readonly property int popoutFilterSegmentHeightPx: 24
    // =========================================================================
    // Popout Header Action Buttons
    // =========================================================================
    /// Offset from Theme.fontSizeSmall for the refresh-error symbol.
    readonly property int popoutErrorBadgeFontSizeDelta: -3
    /// Pixel size of the icon glyph placed inside each header action button.
    readonly property int popoutHeaderButtonIconSizePx: 18
    /// Width and height (square) of each icon button in the popout header.
    readonly property int popoutHeaderButtonSizePx: 28
    /// Offset from Theme.spacingS between popout header buttons.
    readonly property int popoutHeaderButtonSpacingDelta: -2
    /// Duration (ms) of the popout header button-row fade-in / fade-out
    /// animation triggered by hovering the header area.
    readonly property int popoutHeaderFadeDurationMs: 120
    // =========================================================================
    // Popout Repository Group Row
    // =========================================================================
    /// Offset from Theme.spacingS between a group edge and its messages.
    readonly property int popoutGroupContentHorizontalInsetDelta: 0
    /// Fixed pixel height allocated to each repository-group header row when
    /// estimating the required popout window height.
    readonly property int popoutGroupHeaderHeightPx: 38
    /// Offset from Theme.spacingXS for group-header leading content.
    readonly property int popoutGroupHeaderLeadingInsetDelta: 0
    /// Size of the fallback "folder" icon shown when the repo avatar has not
    /// loaded yet.
    readonly property int popoutRepoAvatarFallbackIconSizePx: 18
    /// Offset from Theme.fontSizeSmall for the notification-count badge height.
    readonly property int popoutRepoCountBadgeHeightDelta: 6
    /// Offset from Theme.cornerRadius for notification-count badges.
    readonly property int popoutRepoCountBadgeRadiusDelta: -3
    /// Background opacity of the read-count badge.
    readonly property real popoutRepoCountBadgeReadOpacity: 0.20
    /// Background opacity of the unread-count badge.
    readonly property real popoutRepoCountBadgeUnreadOpacity: 0.18
    /// Offset from Theme.fontSizeSmall for notification-count badges.
    readonly property int popoutRepoCountFontSizeDelta: -2
    /// Width and height (square) of the "mark repo done" button in the group
    /// header.
    readonly property int popoutRepoDoneButtonSizePx: 22
    /// Size of the icon inside the "mark repo done" button.
    readonly property int popoutRepoDoneIconSizePx: 15
    /// Pixel size of the expand / collapse chevron icon in the group header.
    readonly property int popoutRepoExpandIconSizePx: 18
    /// Duration (ms) of the chevron rotation animation when a group is toggled.
    readonly property int popoutRepoExpandRotationDurationMs: 120
    /// Offset from Theme.fontSizeMedium for the repository-group header height.
    readonly property int popoutRepoHeaderHeightDelta: 14
    // =========================================================================
    // Settings Page UI
    // =========================================================================
    /// Fraction of the stats table width allocated to the "Avg sec" column.
    readonly property real settingsStatsAvgDurationColumnWidthRatio: 0.205
    /// Fraction of the stats table width allocated to the "Calls" column.
    readonly property real settingsStatsCallsColumnWidthRatio: 0.205
    /// Offset from Theme.fontSizeSmall for each API stats data row.
    readonly property int settingsStatsDataRowHeightDelta: 8
    /// Offset from Theme.fontSizeSmall for API stats table text.
    readonly property int settingsStatsFontSizeDelta: -2
    /// Offset from Theme.fontSizeSmall for the API stats header row.
    readonly property int settingsStatsHeaderRowHeightDelta: 6
    /// Fraction of the stats table width allocated to the "Refreshes" column.
    readonly property real settingsStatsRefreshesColumnWidthRatio: 0.21
    /// Offset from Theme.spacingXXS between API stats table rows.
    readonly property int settingsStatsRowSpacingDelta: 0
    /// Fraction of the stats table width allocated to the "Scope" column.
    readonly property real settingsStatsScopeColumnWidthRatio: 0.38
    // =========================================================================
    // API Call Statistics
    // =========================================================================
    /// Enables lightweight API/refresh metric collection shown in settings.
    readonly property bool apiCallStatsEnabled: true
    /// How often (ms) the stats singleton prunes entries that have fallen outside
    /// the one-hour rolling window.
    readonly property int statsHourlyPruneIntervalMs: 60000
    /// Refresh durations longer than this threshold are assumed to be caused by
    /// the machine suspending mid-refresh and are excluded from averages (2 min).
    readonly property int statsMaxReasonableRefreshDurationMs: 120000
    /// Width (ms) of the rolling window used for the "last hour" statistics
    /// bucket.
    readonly property int statsOneHourWindowMs: 3600000
    // =========================================================================
    // Performance Debugging
    // =========================================================================
    /// Backward-compatible name for existing perf breadcrumb guards.
    readonly property bool debugPerformanceLogging: verbosePerformanceLogging
    /// Developer mode enables opt-in performance instrumentation. Keep this
    /// false for normal shell use so metrics/logging do not add UI-thread work.
    /// Public flag used by the plugin to enable profiling and development UI.
    readonly property bool isDevMode: true
    /// Master switch for all plugin console output. Development mode is opt-in.
    readonly property bool loggingEnabled: isDevMode
    /// When true, log every profiled operation, not only slow ones.
    readonly property bool profileLogAllOperations: isDevMode
    /// Enables duration profiles for slow/anomalous QML-side operations.
    readonly property bool profileLoggingEnabled: isDevMode
    /// Duration threshold for profile logs. Values above this are suspicious
    /// because they can cost a visible frame on the shell UI thread.
    readonly property int profileSlowOperationThresholdMs: 12
    /// Minimum delayed timer gap logged as a UI-thread stall in DevMode.
    readonly property int uiStallLogThresholdMs: 750
    /// How often the UI-thread stall probe checks for delayed timer delivery.
    readonly property int uiStallProbeIntervalMs: 250
    /// Set to true to emit verbose timing breadcrumbs. Keep this false during
    /// normal diagnosis because log spam can itself slow the shell at startup.
    readonly property bool verbosePerformanceLogging: isDevMode
    // =========================================================================
    // Startup, Refresh and View Timing
    // =========================================================================
    /// Background work that remains busy longer than this is assumed stale. This
    /// is intentionally higher than request timeouts because author/avatar queues
    /// can legitimately keep working for several batches.
    readonly property int refreshBusyStaleMs: 300000
    /// Number of cached author-thread entries inspected per startup recovery
    /// tick for missing avatar files.
    readonly property int startupMissingInfoScanBatchSize: 2
    /// Delay between startup recovery ticks.  This keeps cache-repair work off
    /// the first render frame and lets avatar downloads enter their own queue.
    readonly property int startupMissingInfoScanIntervalMs: 1000
    /// Number of parsed inbox messages applied to the visible popout model per
    /// UI tick.  Keeps startup/cache refreshes from rebuilding delegates in one
    /// long main-thread turn.
    readonly property int viewApplyChunkSize: 5
    /// How often (ms) the view-apply timer ticks while draining pending
    /// inbox message chunks into the visible list.
    readonly property int viewApplyTimerIntervalMs: 16
    /// A UI timer gap above this value usually means the machine slept. If any
    /// network worker is still marked busy after such a gap, reset its runtime
    /// state so future refreshes are not blocked forever.
    readonly property int wakeRefreshRecoveryGapMs: 60000
    // =========================================================================
    // Shared Control Values
    // =========================================================================
    /// Size name of the compact segmented controls in the popup.
    readonly property string compactControlSize: "small"
    /// Opacity of a button icon while its button is disabled, matching Dux.
    readonly property real disabledIconOpacity: 0.38
    /// Degrees a button icon turns when the pointer enters the button.
    readonly property int fullTurnDegrees: 360
}
