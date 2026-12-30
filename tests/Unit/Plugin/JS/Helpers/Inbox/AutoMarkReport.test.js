// AutoMarkReport.test.js - verifies that an auto-marking run counts its outcomes per repository and writes the report lines and failure text.

"use strict";

const assert = require("node:assert/strict");
const { createRegistry, loadModule } = require("../../../../../Helpers/QmlJavaScript");

const report = loadModule("src/Plugin/JS/Helpers/Inbox/AutoMarkReport.js", createRegistry());
const action = loadModule("src/Plugin/JS/Contracts/Automation/AutoMarkAction.js", createRegistry());

// Messages of two repositories and one without a repository, as the rules pass them to the run.
const MESSAGES = [
    { threadId: "1", repository: "owner/one" },
    { threadId: "2", repository: "owner/one" },
    { threadId: "3", repository: "owner/two" },
    { threadId: "4", repository: "" }
];
const ALL_THREAD_IDS = ["1", "2", "3", "4"];
const THIRD_THREAD_ID = "3";
const FAILURE_MESSAGE = "Rejected an invalid inbox mutation request";
const DONE_VERB = "done";
const READ_VERB = "read";
const STOPPED_THREAD_COUNT = 3;

// Copy a value out of the script context, so its arrays compare as plain arrays.
function plain(value) {
    return JSON.parse(JSON.stringify(value));
}

// Reports show one line per repository, sorted by name (the unknown repository sorts first), with the count and the action.
{
    let run = report.addThreads(report.createRun(action.Done), ALL_THREAD_IDS, MESSAGES);
    for (let threadId of ALL_THREAD_IDS) report.recordOutcome(run, threadId, true, "");
    assert.deepEqual(plain(report.summaryLines(run)), [
        "Unknown repository: 1 message auto marked as " + DONE_VERB,
        "owner/one: 2 messages auto marked as " + DONE_VERB,
        "owner/two: 1 message auto marked as " + DONE_VERB
    ]);
    assert.equal(report.failureText(run), "");
}

// A run settles only once its last thread has a result, and a result for a thread that is not pending settles nothing.
{
    let run = report.addThreads(report.createRun(action.Done), ["1", "2"], MESSAGES);
    assert.equal(report.recordOutcome(run, "1", true, ""), false);
    assert.equal(report.recordOutcome(run, "1", true, ""), false, "a second result for one thread is ignored");
    assert.equal(report.recordOutcome(run, "2", true, ""), true);
    assert.deepEqual(plain(report.summaryLines(run)), ["owner/one: 2 messages auto marked as " + DONE_VERB]);
}

// A thread that is already pending is not counted again when the run is extended.
{
    let run = report.addThreads(report.createRun(action.Read), ["1"], MESSAGES);
    report.addThreads(run, ["1", THIRD_THREAD_ID], MESSAGES);
    assert.equal(run.pendingCount, 2);
    report.recordOutcome(run, "1", true, "");
    assert.equal(report.recordOutcome(run, THIRD_THREAD_ID, true, ""), true);
    assert.deepEqual(plain(report.summaryLines(run)), [
        "owner/one: 1 message auto marked as " + READ_VERB,
        "owner/two: 1 message auto marked as " + READ_VERB
    ]);
}

// Partial success: the marked part is reported, and the failed part is reported separately with the first error.
{
    let run = report.addThreads(report.createRun(action.Done), ALL_THREAD_IDS, MESSAGES);
    report.recordOutcome(run, "1", true, "");
    report.recordOutcome(run, "2", false, FAILURE_MESSAGE);
    report.recordOutcome(run, THIRD_THREAD_ID, false, "Another error");
    assert.equal(report.recordOutcome(run, "4", true, ""), true);
    assert.deepEqual(plain(report.summaryLines(run)), [
        "Unknown repository: 1 message auto marked as " + DONE_VERB,
        "owner/one: 1 message auto marked as " + DONE_VERB
    ]);
    assert.equal(
        report.failureText(run),
        "2 messages could not be auto marked as " + DONE_VERB + ". " + FAILURE_MESSAGE
    );
}

// A single failure uses the singular noun, and a failure without an error text states only the count.
{
    let run = report.addThreads(report.createRun(action.Read), [THIRD_THREAD_ID], MESSAGES);
    assert.equal(report.recordOutcome(run, THIRD_THREAD_ID, false, ""), true);
    assert.deepEqual(plain(report.summaryLines(run)), []);
    assert.equal(report.failureText(run), "1 message could not be auto marked as read.");
}

// A stopped run settles its pending threads as stopped: they are neither reported as marked nor as failed, and the marked ones stay in the report.
{
    let run = report.addThreads(report.createRun(action.Done), ALL_THREAD_IDS, MESSAGES);
    report.recordOutcome(run, "1", true, "");
    report.stopRun(run);
    assert.equal(run.pendingCount, 0);
    assert.equal(run.stoppedCount, STOPPED_THREAD_COUNT);
    assert.deepEqual(plain(report.summaryLines(run)), ["owner/one: 1 message auto marked as " + DONE_VERB]);
    assert.equal(report.failureText(run), "", "a stopped thread is not reported as a failure");
}

// A run stopped before any result reports nothing at all.
{
    let run = report.addThreads(report.createRun(action.Done), ["1"], MESSAGES);
    report.stopRun(run);
    assert.deepEqual(plain(report.summaryLines(run)), []);
    assert.equal(report.failureText(run), "");
}

// A run with no outcomes yet reports nothing.
{
    let run = report.createRun(action.Done);
    assert.deepEqual(plain(report.summaryLines(run)), []);
    assert.equal(report.failureText(run), "");
}

console.log("AutoMarkReport tests passed");
