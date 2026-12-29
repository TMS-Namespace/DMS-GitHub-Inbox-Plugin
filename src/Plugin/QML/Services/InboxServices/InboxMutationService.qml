// InboxMutationService.qml - runs one provider-built inbox mutation and reports its result.
pragma ComponentBehavior: Bound

import "../.."
import "../../../JS/Contracts/Inbox/InboxOperationKind.js" as InboxOperationKind
import QtQuick
import Quickshell.Io

Item {
    id: service

    property bool isLoading: false
    property bool isOperating: false
    property int operationGeneration: 0
    property var providerApi: null
    property string token: ""

    signal mutationFinished(string actionType, string threadId, string repositoryFullName, bool success, string errorMessage)
    signal operationError(string errorMessage)

    // Ignore results from processes that belonged to the previous widget state.
    function reset() {
        operationGeneration = operationGeneration + 1;
        isOperating = false;
    }

    // Start a validated provider request; the provider keeps the credential on stdin, never in process arguments.
    function run(request, actionType, threadId, repositoryFullName) {
        if (!request) {
            operationError("The provider rejected this inbox operation.");
            PluginLogger.error("provider", "Rejected an invalid inbox mutation request");
            return ;
        }
        if (!token || isOperating || isLoading)
            return ;

        isOperating = true;
        ApiCallStats.recordCalls(1);
        // Command and running are set on creation, so the process starts with them already in place.
        operationComponentDef.createObject(service, {
            "actionType": actionType || InboxOperationKind.ThreadRead,
            "threadId": threadId || "",
            "repositoryFullName": repositoryFullName || "",
            "generation": operationGeneration,
            "command": request.command,
            "requestStdin": request.stdin,
            "running": true
        });
    }

    visible: false

    Component {
        id: operationComponentDef

        Process {
            id: mutationProcess

            property string _buffer: ""
            property string actionType: InboxOperationKind.ThreadRead
            property int generation: 0
            property string repositoryFullName: ""
            property string requestStdin: ""
            property string threadId: ""

            stdinEnabled: true
            onExited: (exitCode) => {
                if (generation !== service.operationGeneration) {
                    destroy();
                    return ;
                }
                service.isOperating = false;
                if (exitCode !== 0) {
                    PluginLogger.error("operate", "Inbox operation failed with exit code " + exitCode);
                    service.mutationFinished(actionType, threadId, repositoryFullName, false, "Action failed. Check token permissions.");
                    destroy();
                    return ;
                }
                let result = service.providerApi.readMutationResult(_buffer);
                service.mutationFinished(actionType, threadId, repositoryFullName, result.success, result.errorMessage);
                destroy();
            }
            onStarted: {
                write(requestStdin);
                stdinEnabled = false;
                requestStdin = "";
            }

            stdout: SplitParser {
                onRead: (line) => {
                    return mutationProcess._buffer += line;
                }
            }

        }

    }

}
