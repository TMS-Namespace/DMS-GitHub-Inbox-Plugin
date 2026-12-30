// ToggleSetting.qml - stand-in for a persisted host boolean setting.
import QtQuick

Item {
    property bool defaultValue: false
    property string description: ""
    required property string label
    required property string settingKey
    property bool value: defaultValue
    // Saves wait until the saved value has been loaded, as the host toggle does, so a default never overwrites a saved choice.
    property bool isInitialized: false

    function _findSettings() {
        let current = parent;
        while (current) {
            if (current["load" + "Value"] && current["save" + "Value"])
                return current;

            current = current.parent;
        }
        return null;
    }

    function loadValue() {
        let settings = _findSettings();
        if (settings) {
            value = settings.loadValue(settingKey, defaultValue);
            isInitialized = true;
        }
    }

    onValueChanged: {
        if (!isInitialized)
            return ;

        let settings = _findSettings();
        if (settings)
            settings.saveValue(settingKey, value);

    }
}
