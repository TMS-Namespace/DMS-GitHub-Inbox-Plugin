// CachePayload.test.qml - verifies contract types expose typed data-holder defaults.
import QtQuick
import QtTest

TestCase {
    function createContract(relativePath) {
        let component = Qt.createComponent(relativePath);
        compare(component.status, Component.Ready, component.errorString());
        return component.createObject(this);
    }

    function test_cachePayloadHasTypedDefaults() {
        let payload = createContract("../../../../../src/Plugin/QML/Contracts/CachePayload.qml");
        compare(payload.version, 0);
        compare(payload.lastFetched, 0);
        compare(payload.notifications.length, 0);
        payload.destroy();
    }

    name: "Contracts"
}
