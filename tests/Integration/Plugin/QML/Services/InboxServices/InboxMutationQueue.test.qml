// InboxMutationQueue.test.qml - tests distinct queue ordering and reset behavior.
import "../../../../../../src/Plugin/QML"
import QtQuick
import QtTest

TestCase {
    // Number of Done thread IDs queued at the start of the compaction scenario.
    readonly property int queuedThreadCount: 40
    // Takes made before the requeue: one more than the compaction threshold, so the consumed prefix is cut first.
    readonly property int takenBeforeRequeueCount: queue.consumedPrefixCompactionThreshold + 1

    function init() {
        queue.reset();
    }

    function test_compactionAndRequeueKeepPendingOrder() {
        let threads = [];
        for (let index = 0; index < queuedThreadCount; index++) threads.push(String(index))
        queue.enqueueDone(threads);
        for (let index = 0; index < takenBeforeRequeueCount; index++) compare(queue.takeDone(), String(index))
        queue.enqueueDone(["1", "39", "40"]);
        for (let index = takenBeforeRequeueCount; index < queuedThreadCount; index++) compare(queue.takeDone(), String(index))
        compare(queue.takeDone(), "1");
        compare(queue.takeDone(), "40");
        verify(!queue.hasPending);
    }

    function test_distinctRequestsKeepIndependentOrder() {
        queue.enqueueDone(["a", "b", "a", ""]);
        queue.enqueueDone(["b", "c"]);
        queue.enqueueRead(["b", "b", "a"]);
        verify(queue.hasPending);
        compare(queue.takeRead(), "b");
        compare(queue.takeDone(), "a");
        compare(queue.takeDone(), "b");
        compare(queue.takeRead(), "a");
        compare(queue.takeDone(), "c");
        compare(queue.takeRead(), "");
        compare(queue.takeDone(), "");
        verify(!queue.hasPending);
    }

    function test_resetDiscardsBothQueues() {
        queue.enqueueDone(["a"]);
        queue.enqueueRead(["b"]);
        queue.reset();
        verify(!queue.hasPending);
        compare(queue.takeDone(), "");
        compare(queue.takeRead(), "");
    }

    name: "InboxMutationQueue"

    InboxMutationQueue {
        id: queue
    }

}
