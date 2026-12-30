// SettingsSlider.qml - persisted numeric setting that shows its current value above the slider.
pragma ComponentBehavior: Bound

import QtQuick
import qs.Common
import qs.DCommon.Widgets

Column {
    id: sliderSetting

    required property int defaultValue
    property string description: ""
    required property string label
    property alias maximum: slider.maximum
    property alias minimum: slider.minimum
    required property string settingKey
    required property string unit
    // The slider owns the value, because dragging it would break a binding from outside.
    property alias value: slider.value

    // Find the host settings page at or above the candidate; it saves and loads plugin values.
    function findSettings(candidate) {
        return !candidate || (candidate.saveValue && candidate.loadValue) ? candidate : findSettings(candidate.parent);
    }

    // Show the saved value, or the default when nothing is saved yet.
    function loadValue() {
        let settings = findSettings(parent);
        slider.value = settings ? settings.loadValue(settingKey, defaultValue) : defaultValue;
    }

    // Save only values the user picked, never the ones loaded into the slider.
    function saveChosenValue(chosenValue) {
        let settings = findSettings(parent);
        if (settings)
            settings.saveValue(settingKey, chosenValue);

    }

    spacing: Theme.spacingS
    width: parent.width
    Component.onCompleted: loadValue()

    // An empty label hides the heading, for a slider whose paired toggle already names it.
    StyledText {
        color: Theme.surfaceText
        font.pixelSize: Theme.fontSizeMedium
        font.weight: Font.Medium
        objectName: "settingsSliderLabel"
        text: sliderSetting.label
        visible: sliderSetting.label !== ""
    }

    StyledText {
        color: Theme.surfaceVariantText
        font.pixelSize: Theme.fontSizeSmall
        text: sliderSetting.description
        visible: sliderSetting.description !== ""
        width: parent.width
        wrapMode: Text.WordWrap
    }

    StyledText {
        color: Theme.surfaceText
        font.pixelSize: Theme.fontSizeMedium
        horizontalAlignment: Text.AlignRight
        objectName: "settingsSliderValue"
        text: slider.value + " " + sliderSetting.unit + (slider.value === 1 ? "" : "s")
        width: parent.width
    }

    DSlider {
        id: slider

        objectName: "settingsSlider"
        // Arrow up and down belong to page navigation, as with the sliders of Dux settings.
        upDownKeysStep: false
        wheelEnabled: false
        width: parent.width
        onSliderValueChanged: (newValue) => {
            return sliderSetting.saveChosenValue(newValue);
        }
    }

}
