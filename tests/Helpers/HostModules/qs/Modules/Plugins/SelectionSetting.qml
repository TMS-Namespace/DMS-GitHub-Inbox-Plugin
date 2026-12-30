// SelectionSetting.qml - stand-in for a persisted host selection setting.
import QtQuick

Item {
    property string defaultValue: ""
    property string description: ""
    required property string label
    required property var options
    required property string settingKey
    // Not bound to the default: a binding would save the default while the control is still being built, over the saved choice.
    property string value

    function _findSettings() {
        let current = parent;
        while (current) {
            if (current["load" + "Value"] && current["save" + "Value"])
                return current;

            current = current.parent;
        }
        return null;
    }

    // Show the saved choice, or the default when nothing is saved or there is no host page.
    function loadValue() {
        let settings = _findSettings();
        value = settings ? settings.loadValue(settingKey, defaultValue) : defaultValue;
    }

    // Load the saved choice once the control exists, as the host selection does.
    Component.onCompleted: loadValue()
    onValueChanged: {
        let settings = _findSettings();
        if (settings)
            settings.saveValue(settingKey, value);

    }
}
