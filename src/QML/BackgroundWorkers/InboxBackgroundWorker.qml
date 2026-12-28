// InboxBackgroundWorker.qml - Fetches GitHub inbox messages via curl, parses in background
//
// Encapsulates the multi-page curl fetch and WorkerScript-based JSON parsing.
// Emits signals for each phase of the result so the parent can update state.

pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Io
import ".."

Item {
    id: fetcher

    property int fetchGeneration: 0
    property bool fetchQueued: false
    property string fetchSplitToken: GitHubConstants.fetchPayloadSplitToken

    // -- State ----------------------------------------------------------------
    property bool isLoading: false
    property int maxPages: GitHubConstants.defaultFetchPageLimit
    property int parseRequestSeq: 0
    property var parserWorker: null
    property bool parserWorkerEnabled: true
    property var providerApi: null

    // -- Configuration --------------------------------------------------------
    property string token: ""

    // =========================================================================
    //  WORKER SCRIPT (author results are forwarded via authorResultReceived)
    // =========================================================================

    signal authorResultReceived(var message)

    // -- Signals --------------------------------------------------------------
    signal fetchBegin(int totalCount, int unreadCount)
    signal fetchChunk(var items, bool isLast)
    signal fetchComplete(var items, int unreadCount)
    signal fetchError(string errorMessage)

    // Translate curl stderr into a user-facing network, authentication or API error.
    function _describeFetchFailure(stderrText) {
        let text = String(stderrText || "");
        let lower = text.toLowerCase();

        if (lower.indexOf("could not resolve host") >= 0)
            return "Connection error: could not resolve api.github.com.";
        if (lower.indexOf("failed to connect") >= 0 || lower.indexOf("connection refused") >= 0)
            return "Connection error: failed to connect to GitHub.";
        if (lower.indexOf("timed out") >= 0 || lower.indexOf("operation timed out") >= 0)
            return "Connection error: GitHub request timed out.";
        if (lower.indexOf("ssl") >= 0 || lower.indexOf("certificate") >= 0)
            return "Connection error: TLS/SSL failure while contacting GitHub.";
        if (lower.indexOf("401") >= 0 || lower.indexOf("bad credentials") >= 0)
            return "Authentication error: GitHub token was rejected.";
        if (lower.indexOf("403") >= 0 || lower.indexOf("rate limit") >= 0)
            return "GitHub API error: request was forbidden or rate limited.";
        return "GitHub request failed. Check token or network.";
    }
    // Read the last numeric stderr marker, returning zero when it is absent or invalid.
    function _parseFetchMarker(lines, marker) {
        let source = lines || [];
        for (let index = source.length - 1; index >= 0; index--) {
            let line = String(source[index] || "").trim();
            if (line.indexOf(marker) !== 0)
                continue;
            let value = parseInt(line.substring(marker.length));
            return isNaN(value) ? 0 : value;
        }
        return 0;
    }

    // =========================================================================
    //  PUBLIC API
    // =========================================================================

    // -- Perf logging helper --------------------------------------------------
    function _perfLog(label) {
        PluginLogger.debug("InboxBackgroundWorker", label);
    }
    // Build paginated inbox and participation fetches, each stopping at its last page or the page limit.
    function buildDynamicFetchCommand(pageLimit) {
        // Dux v2's dms dl cannot read headers from stdin or a file; curl -H @- avoids exposing the token in argv.
        let retryPolicy = providerApi.getRetryPolicy();
        // Local path of the script; the URL form percent-encodes spaces.
        let scriptPath = decodeURIComponent(String(Qt.resolvedUrl("FetchInbox.sh")).replace("file://", ""));

        return ["bash", scriptPath, fetchSplitToken, String(GitHubConstants.messagesApiPageSize), String(pageLimit), String(GitHubConstants.curlConnectTimeoutSeconds), String(GitHubConstants.curlMaxTimeSeconds), GitHubConstants.httpAcceptHeader, GitHubConstants.githubApiVersionHeader, providerApi.buildInboxUrl(), String(retryPolicy.http2RetryCount), String(retryPolicy.http2RetryDelayBaseSeconds), String(retryPolicy.retryCount), String(retryPolicy.maximumRetryTimeSeconds)];
    }
    // Invalidate pending generations so obsolete responses cannot enter current state.
    function cancel() {
        fetchGeneration = fetchGeneration + 1;
        parseRequestSeq = parseRequestSeq + 1;
        isLoading = false;
        fetchQueued = false;
    }
    // Start a bounded request cycle using the currently configured provider facade.
    function fetch() {
        _perfLog("fetch --- called");
        if (!token)
            return;
        if (!providerApi) {
            fetchError("The GitHub provider is unavailable.");
            return;
        }

        if (isLoading) {
            fetchQueued = true;
            return;
        }

        isLoading = true;
        let generation = fetchGeneration;
        ApiCallStats.resetSession();

        let command = buildDynamicFetchCommand(maxPages);
        _perfLog("fetch --- spawning curl, maxPages=" + maxPages);
        fetchComponentDef.createObject(fetcher, {
            generation: generation,
            requestToken: token,
            command: command,
            running: true
        });
    }
    // Consume one deferred request after the current generation has finished.
    function retryIfQueued() {
        if (fetchQueued) {
            fetchQueued = false;
            Qt.callLater(fetch);
        }
    }

    // Expose sendMessage for AuthorBackgroundWorker to offload parsing
    function sendWorkerMessage(message) {
        if (parserWorker)
            parserWorker.sendMessage(message);
    }

    visible: false

    // =========================================================================
    //  PROCESS COMPONENT
    // =========================================================================

    Component {
        id: fetchComponentDef

        Process {
            id: fetchProcess

            property var _chunks: []
            property var _stderrLines: []
            property int generation: 0
            property string requestToken: ""

            stdinEnabled: true

            stderr: SplitParser {
                onRead: line => {
                    let trimmed = line.trim();
                    if (trimmed)
                        fetchProcess._stderrLines.push(trimmed);
                }
            }
            stdout: SplitParser {
                onRead: line => fetchProcess._chunks.push(line)
            }

            onExited: exitCode => {
                if (generation !== fetcher.fetchGeneration) {
                    destroy();
                    return;
                }

                if (exitCode !== 0) {
                    PluginLogger.error("fetch", "GitHub inbox request failed with exit code " + exitCode);
                    fetcher.isLoading = false;
                    fetcher.fetchError(fetcher._describeFetchFailure(fetchProcess._stderrLines.join("\n")));
                    fetcher.retryIfQueued();
                    destroy();
                    return;
                }

                let nextSeq = fetcher.parseRequestSeq + 1;
                fetcher.parseRequestSeq = nextSeq;
                let pageCount = fetcher._parseFetchMarker(fetchProcess._stderrLines, "__GH_FETCH_PAGES=");
                let participatingPageCount = fetcher._parseFetchMarker(fetchProcess._stderrLines, "__GH_FETCH_PARTICIPATING_PAGES=");
                let retryCount = fetcher._parseFetchMarker(fetchProcess._stderrLines, "__GH_FETCH_RETRIES=");
                if (pageCount > 0)
                    ApiCallStats.recordCalls(pageCount + participatingPageCount + retryCount);
                fetcher._perfLog("curl done, sending payload to WorkerScript (len=" + (fetchProcess._chunks.join("\n").length) + ")");
                if (!fetcher.parserWorker) {
                    fetcher.isLoading = false;
                    fetcher.fetchError("The inbox parser is unavailable.");
                    fetcher.retryIfQueued();
                    destroy();
                    return;
                }
                fetcher.parserWorker.sendMessage({
                    seq: nextSeq,
                    payloadText: fetchProcess._chunks.join("\n") + "\n",
                    separator: fetcher.fetchSplitToken,
                    allSegmentCount: pageCount,
                    participatingSegmentCount: participatingPageCount,
                    chunkSize: GitHubConstants.messagesParseChunkSize
                });

                destroy();
            }
            onStarted: {
                write(requestToken + "\n");
                stdinEnabled = false;
                requestToken = "";
            }
        }
    }
    Loader {
        id: parserWorkerLoader

        active: fetcher.parserWorkerEnabled

        sourceComponent: Component {
            WorkerScript {
                source: Qt.resolvedUrl("../../JS/Integrations/GitHub/InboxParserBackgroundWorker.js")

                onMessage: function (message) {
                    fetcher._perfLog("WorkerScript message: action=" + (message.action || "inbox") + " phase=" + (message.phase || "n/a"));
                    // Author parse results are forwarded to the parent (AuthorBackgroundWorker
                    // will connect to the authorResultReceived signal).
                    if (message.action === "authorsResult") {
                        fetcher.authorResultReceived(message);
                        return;
                    }

                    if (message.seq !== fetcher.parseRequestSeq)
                        return;
                    if (message.error) {
                        if (message.failure)
                            PluginLogger.error("inbox parser", message.failure.details);
                        fetcher.isLoading = false;
                        fetcher.fetchError(message.error);
                        fetcher.retryIfQueued();
                        return;
                    }

                    if (message.phase === "begin") {
                        let totalCount = parseInt(message.totalCount || 0);
                        let unreadCount = parseInt(message.unreadCount || 0);
                        fetcher.fetchBegin(totalCount, unreadCount);

                        if (totalCount === 0) {
                            fetcher.isLoading = false;
                            fetcher.retryIfQueued();
                        }
                        return;
                    }

                    if (message.phase === "chunk") {
                        let chunk = message.items || [];
                        fetcher.fetchChunk(chunk, !!message.isLast);

                        if (message.isLast) {
                            fetcher.isLoading = false;
                            fetcher.retryIfQueued();
                        }
                        return;
                    }

                    // Legacy single-message path
                    fetcher.fetchComplete(message.items || [], parseInt(message.unreadCount || 0));
                    fetcher.isLoading = false;
                    fetcher.retryIfQueued();
                }
            }
        }

        onItemChanged: fetcher.parserWorker = item
    }
}
