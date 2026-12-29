// WorkerControl.qml - distinguishes Qt's own multi-worker diagnostics from plugin warnings.
import QtQuick
import Quickshell

ShellRoot {
    id: root

    // Delay before quitting after both replies, and the limit that stops a hung run, in milliseconds.
    readonly property int finishDelayMs: 50
    readonly property int timeoutMs: 5000
    property int replies: 0

    Component.onCompleted: {
        first.sendMessage({
        });
        second.sendMessage({
        });
    }
    onRepliesChanged: {
        if (replies === 2) {
            console.info("WORKER_CONTROL_PASSED");
            finish.start();
        }
    }

    WorkerScript {
        id: first

        source: "./Echo.js"
        onMessage: root.replies++
    }

    WorkerScript {
        id: second

        source: "./Echo.js"
        onMessage: root.replies++
    }

    Timer {
        id: finish

        interval: root.finishDelayMs
        onTriggered: Qt.exit(0)
    }

    Timer {
        interval: root.timeoutMs
        running: true
        onTriggered: Qt.exit(1)
    }

}
