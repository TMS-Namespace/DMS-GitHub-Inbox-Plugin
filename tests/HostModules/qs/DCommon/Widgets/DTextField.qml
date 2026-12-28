// DTextField.qml - stand-in for the host's password-capable text input.

import QtQuick

TextInput {
    property bool isError: false
    property bool passwordVisible: false
    property string placeholderText: ""
    property bool showPasswordToggle: false

    signal focusStateChanged(bool hasFocus)

    // Report whether the input holds keyboard focus.
    function getActiveFocus() {
        return activeFocus;
    }
}
