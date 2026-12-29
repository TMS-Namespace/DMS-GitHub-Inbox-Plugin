// AuthorRequestService.qml - starts provider-built author-detail fetches and writes each request's stdin.
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Io

Item {
    id: service

    // The active provider's API, which builds every author request as a command plus stdin.
    property var providerApi: null

    signal finished(var request, int generation, int exitCode, string buffer, int bufferBytes, real startedAt)

    // Start one already-validated request; its owner tracks concurrency and generation.
    function startRequest(request, generation, token) {
        let providerRequest = request.automaticPrefetch ? service.providerApi.buildAuthorExpansionRequest(token, request.urls) : service.providerApi.buildAuthorFetchRequest(token, request.urls);
        authorFetchComponentDef.createObject(service, {
            "request": request,
            "generation": generation,
            "command": providerRequest.command,
            "requestStdin": providerRequest.stdin,
            "running": true
        });
    }

    visible: false

    Component {
        id: authorFetchComponentDef

        Process {
            id: authorFetchProcess

            property string buffer: ""
            property int bufferBytes: 0
            property int generation: 0
            property var request: null
            property string requestStdin: ""
            property real startedAt: Date.now()

            stdinEnabled: true
            onExited: (exitCode) => {
                service.finished(request, generation, exitCode, buffer, bufferBytes, startedAt);
                destroy();
            }
            onStarted: {
                write(requestStdin);
                stdinEnabled = false;
                requestStdin = "";
            }

            stdout: SplitParser {
                onRead: (line) => {
                    authorFetchProcess.buffer += line + "\n";
                    authorFetchProcess.bufferBytes += line.length + 1;
                }
            }

        }

    }

}
