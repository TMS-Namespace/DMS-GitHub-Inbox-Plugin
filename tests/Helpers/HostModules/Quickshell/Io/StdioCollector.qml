// StdioCollector.qml - headless stream collector for Process tests; it joins the lines a simulated run writes and reports the stream as finished.
import QtQuick

QtObject {
    property string text: ""

    signal streamFinished()

    // Report that the simulated stream has ended, before the process exit is delivered.
    function finish() {
        streamFinished();
    }

    // Append one simulated output line, separated from earlier lines by a newline.
    function read(line) {
        text = text.length > 0 ? text + "\n" + line : line;
    }

}
