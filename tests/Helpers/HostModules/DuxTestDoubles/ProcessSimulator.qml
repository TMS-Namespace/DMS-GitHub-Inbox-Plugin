// ProcessSimulator.qml - test script for the headless Process stand-in: it decides what each started command prints and how it exits.
pragma Singleton

import QtQuick

QtObject {
    // The script that decides each started command's output; reset restores the silent default.
    property var responder: silentResponder
    // Every command started since the last reset, with the stdin each received.
    property var runs: []

    // Return {exitCode, stdout, stderr} for a command and the stdin it received; the default succeeds silently.
    function silentResponder(command, stdinText) {
        return {
            "exitCode": 0,
            "stdout": [],
            "stderr": []
        };
    }

    // Restore the default script and forget earlier runs, so each test starts clean.
    function reset() {
        responder = silentResponder;
        runs = [];
    }

    // Record a started command and return the output its script gives, with missing fields defaulted.
    function runCommand(command, stdinText) {
        runs = runs.concat([{
            "command": command,
            "stdin": stdinText
        }]);
        let result = responder(command, stdinText) || ({
        });
        return {
            "exitCode": result.exitCode || 0,
            "stdout": result.stdout || [],
            "stderr": result.stderr || []
        };
    }

}
