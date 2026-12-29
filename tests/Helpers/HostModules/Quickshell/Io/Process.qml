// Process.qml - headless Quickshell.Io Process for unit tests; it records its command and stdin, then reports the output ProcessSimulator scripts for it.
import DuxTestDoubles
import QtQuick

QtObject {
    property var arguments: []
    property var command: []
    property bool running: false
    property var stderr: null
    property bool stdinEnabled: false
    property var stdout: null
    // Text the owner wrote to stdin since the process started.
    property string writtenText: ""

    signal exited(int exitCode, int exitStatus)
    signal started()

    // Emit started, then the scripted stdout and stderr lines, then exit with the scripted code.
    function simulateRun() {
        if (!running)
            return ;

        started();
        let result = ProcessSimulator.runCommand(command, writtenText);
        if (stdout)
            for (let index = 0; index < result.stdout.length; index++) stdout.read(result.stdout[index]);

        if (stderr)
            for (let index = 0; index < result.stderr.length; index++) stderr.read(result.stderr[index]);

        // Streams end before the exit is delivered, as they do for a real process.
        if (stdout && stdout.finish)
            stdout.finish();

        if (stderr && stderr.finish)
            stderr.finish();

        running = false;
        exited(result.exitCode, 0);
    }

    // Start the simulated run; like a real process, it reports on a later event-loop turn.
    function start() {
        running = true;
    }

    // Keep the text written to stdin, which the simulator receives with the command.
    function write(value) {
        writtenText += value;
    }

    onRunningChanged: {
        if (running)
            Qt.callLater(simulateRun);

    }
}
