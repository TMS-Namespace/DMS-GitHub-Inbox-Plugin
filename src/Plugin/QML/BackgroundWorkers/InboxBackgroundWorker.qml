// InboxBackgroundWorker.qml - Runs the provider's paginated inbox fetch and parses its payload in the provider's WorkerScript.
//
// The active provider builds each fetch as a command plus stdin and reads its stderr markers and failures.
// Emits signals for each phase of the result so the parent can update state.
import ".."
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Io

Item {
    // =========================================================================
    //  WORKER SCRIPT (author results are forwarded via authorResultReceived)
    // =========================================================================
    // =========================================================================
    //  PUBLIC API
    // =========================================================================
    // =========================================================================
    //  PROCESS COMPONENT
    // =========================================================================

    id: fetcher

    property int fetchGeneration: 0
    property bool fetchQueued: false
    // -- State ----------------------------------------------------------------
    property bool isLoading: false
    property int maxPages: ProvidersManager.activeProperties.defaultPageLimit
    property int parseRequestSeq: 0
    property var parserWorker: null
    property bool parserWorkerEnabled: true
    property var providerApi: null
    // -- Configuration --------------------------------------------------------
    property string token: ""

    signal authorResultReceived(var message)
    // -- Signals --------------------------------------------------------------
    signal fetchBegin(int totalCount, int unreadCount)
    signal fetchChunk(var items, bool isLast)
    signal fetchComplete(var items, int unreadCount)
    signal fetchError(string errorMessage)

    // -- Perf logging helper --------------------------------------------------
    function _perfLog(label) {
        PluginLogger.debug("InboxBackgroundWorker", label);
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
            return ;

        if (!providerApi) {
            fetchError("The provider is unavailable.");
            return ;
        }
        if (isLoading) {
            fetchQueued = true;
            return ;
        }
        isLoading = true;
        let generation = fetchGeneration;
        ApiCallStats.resetSession();
        let request = providerApi.buildInboxFetchRequest(token, maxPages);
        _perfLog("fetch --- spawning provider fetch, maxPages=" + maxPages);
        fetchComponentDef.createObject(fetcher, {
            "generation": generation,
            "command": request.command,
            "requestStdin": request.stdin,
            "running": true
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

    Component {
        id: fetchComponentDef

        Process {
            id: fetchProcess

            property var _chunks: []
            property var _stderrLines: []
            property int generation: 0
            property string requestStdin: ""

            stdinEnabled: true
            onExited: (exitCode) => {
                if (generation !== fetcher.fetchGeneration) {
                    destroy();
                    return ;
                }
                if (exitCode !== 0) {
                    PluginLogger.error("fetch", "Inbox request failed with exit code " + exitCode);
                    fetcher.isLoading = false;
                    fetcher.fetchError(fetcher.providerApi.describeFetchFailure(fetchProcess._stderrLines.join("\n")));
                    fetcher.retryIfQueued();
                    destroy();
                    return ;
                }
                let nextSeq = fetcher.parseRequestSeq + 1;
                fetcher.parseRequestSeq = nextSeq;
                let summary = fetcher.providerApi.readFetchSummary(fetchProcess._stderrLines);
                ApiCallStats.recordCalls(summary.callCount);
                fetcher._perfLog("fetch done, sending payload to WorkerScript (len=" + (fetchProcess._chunks.join("\n").length) + ")");
                if (!fetcher.parserWorker) {
                    fetcher.isLoading = false;
                    fetcher.fetchError("The inbox parser is unavailable.");
                    fetcher.retryIfQueued();
                    destroy();
                    return ;
                }
                fetcher.parserWorker.sendMessage(fetcher.providerApi.buildInboxParseRequest(nextSeq, fetchProcess._chunks, summary));
                destroy();
            }
            onStarted: {
                write(requestStdin);
                stdinEnabled = false;
                requestStdin = "";
            }

            stderr: SplitParser {
                onRead: (line) => {
                    let trimmed = line.trim();
                    if (trimmed)
                        fetchProcess._stderrLines.push(trimmed);

                }
            }

            stdout: SplitParser {
                onRead: (line) => {
                    return fetchProcess._chunks.push(line);
                }
            }

        }

    }

    Loader {
        id: parserWorkerLoader

        active: fetcher.parserWorkerEnabled
        onItemChanged: fetcher.parserWorker = item

        sourceComponent: Component {
            WorkerScript {
                source: ProvidersManager.activeEntry.parserWorkerSource
                onMessage: function(message) {
                    fetcher._perfLog("WorkerScript message: action=" + (message.action || "inbox") + " phase=" + (message.phase || "n/a"));
                    // Author parse results are forwarded to the parent (AuthorBackgroundWorker
                    // will connect to the authorResultReceived signal).
                    if (message.action === "authorsResult") {
                        fetcher.authorResultReceived(message);
                        return ;
                    }
                    if (message.seq !== fetcher.parseRequestSeq)
                        return ;

                    if (message.error) {
                        if (message.failure)
                            PluginLogger.error("inbox parser", message.failure.details);

                        fetcher.isLoading = false;
                        fetcher.fetchError(message.error);
                        fetcher.retryIfQueued();
                        return ;
                    }
                    if (message.phase === "begin") {
                        let totalCount = parseInt(message.totalCount || 0);
                        let unreadCount = parseInt(message.unreadCount || 0);
                        fetcher.fetchBegin(totalCount, unreadCount);
                        if (totalCount === 0) {
                            fetcher.isLoading = false;
                            fetcher.retryIfQueued();
                        }
                        return ;
                    }
                    if (message.phase === "chunk") {
                        let chunk = message.items || [];
                        fetcher.fetchChunk(chunk, !!message.isLast);
                        if (message.isLast) {
                            fetcher.isLoading = false;
                            fetcher.retryIfQueued();
                        }
                        return ;
                    }
                    // Legacy single-message path
                    fetcher.fetchComplete(message.items || [], parseInt(message.unreadCount || 0));
                    fetcher.isLoading = false;
                    fetcher.retryIfQueued();
                }
            }

        }

    }

}
