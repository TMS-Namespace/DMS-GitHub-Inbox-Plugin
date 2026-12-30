// AutoMarkReport.js - counts the outcome of one auto-marking run per repository and writes the lines that report it.
// A run holds the threads auto-marking selected for one action. Each thread settles once: as marked, as failed by the provider, or as stopped when a reset dropped its request. The run settles when its last thread does, so one report covers the whole run.
// A stopped thread is not a failure: the request may have reached the provider, so the report leaves it out rather than claim it failed.
// Pure helpers: callers pass plain threads and results, and receive plain values or text.

.pragma library

.import "../../Contracts/Automation/AutoMarkAction.js" as AutoMarkAction

// Repository label for a message that does not name its repository.
var unknownRepositoryLabel = "Unknown repository";
// Count that uses the singular noun in the report and failure texts.
var singularCount = 1;

// Start a run for one action, with no threads yet.
function createRun(action) {
    return {
        action: action,
        failedCount: 0,
        firstError: "",
        markedByRepository: {},
        pendingCount: 0,
        pendingThreadIds: {},
        repositoryByThread: {},
        stoppedCount: 0
    };
}

// Add the selected threads to the run, taking each repository from the messages; a thread that is already pending is not counted twice.
function addThreads(run, threadIds, messages) {
    let repositoryById = {};
    for (let message of messages || []) repositoryById[message.threadId] = String(message.repository || "").trim();

    for (let threadId of threadIds) {
        if (isPending(run, threadId)) continue;

        run.pendingThreadIds[threadId] = true;
        run.pendingCount += 1;
        run.repositoryByThread[threadId] = repositoryById[threadId] || "";
    }
    return run;
}

// Report whether a thread still waits for its result in the run.
function isPending(run, threadId) {
    return run.pendingThreadIds[threadId] === true;
}

// Record the result of one pending thread; returns true when that result settled the run, and false when the thread was not pending.
function recordOutcome(run, threadId, succeeded, errorMessage) {
    if (!isPending(run, threadId)) return false;

    delete run.pendingThreadIds[threadId];
    run.pendingCount -= 1;
    let repository = run.repositoryByThread[threadId];
    if (succeeded) {
        run.markedByRepository[repository] = (run.markedByRepository[repository] || 0) + 1;
    } else {
        run.failedCount += 1;
        if (!run.firstError) run.firstError = String(errorMessage || "").trim();
    }
    return run.pendingCount === 0;
}

// Settle every thread still pending as stopped, for a run whose requests will never finish, such as one cleared by a sign-out or a stalled queue.
function stopRun(run) {
    for (let threadId of Object.keys(run.pendingThreadIds)) {
        delete run.pendingThreadIds[threadId];
        run.pendingCount -= 1;
        run.stoppedCount += 1;
    }
    return run;
}

// The notification lines for the marked threads: one line per repository, in name order, with its count and the action.
function summaryLines(run) {
    let lines = [];
    let repositories = Object.keys(run.markedByRepository).sort();
    for (let repository of repositories) {
        let name = repository || unknownRepositoryLabel;
        let count = run.markedByRepository[repository];
        lines.push(name + ": " + count + " " + messageNoun(count) + " auto marked as " + actionVerb(run.action));
    }
    return lines;
}

// The notification text for the threads that the provider rejected, or an empty string when none failed.
// Stopped threads are left out, because a reset does not say whether the provider ever received their requests.
function failureText(run) {
    if (run.failedCount === 0) return "";

    let text =
        run.failedCount +
        " " +
        messageNoun(run.failedCount) +
        " could not be auto marked as " +
        actionVerb(run.action) +
        ".";
    return run.firstError ? text + " " + run.firstError : text;
}

// The noun that follows a count: "message" for one, "messages" otherwise.
function messageNoun(count) {
    return count === singularCount ? "message" : "messages";
}

// The lowercase verb of an action, as the report sentences use it: "done" or "read".
function actionVerb(action) {
    return AutoMarkAction.name(action).toLowerCase();
}
