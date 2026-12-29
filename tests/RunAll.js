// RunAll.js - runs dependency-free JavaScript and headless QML tests.

"use strict";

const childProcess = require("node:child_process");
const fs = require("node:fs");
const path = require("node:path");
const { unexpectedWarnings, nativeWarnings } = require("./Helpers/QmlWarnings");
const { createTestEnvironment } = require("./Helpers/TestEnvironment");

const repositoryRoot = path.resolve(__dirname, "..");
const liveFolder = "tests/Integration/Live/";
// Time limits in milliseconds for the native runtime processes, and the output size they may print.
const CONTROL_TIMEOUT_MS = 10000;
const RUNTIME_TIMEOUT_MS = 20000;
const DUX_CONTROLS_TIMEOUT_MS = 15000;
const BYTES_PER_MEBIBYTE = 1048576;
const MAXIMUM_OUTPUT_MEBIBYTES = 16;

// Return every file under a folder whose name ends with the suffix, as repository-relative paths in a stable order.
function findTestFiles(directory, suffix) {
    const found = [];
    for (const entry of fs.readdirSync(directory, { withFileTypes: true })) {
        const location = path.join(directory, entry.name);
        if (entry.isDirectory()) found.push(...findTestFiles(location, suffix));
        else if (entry.name.endsWith(suffix))
            found.push(path.relative(repositoryRoot, location).split(path.sep).join("/"));
    }
    return found.sort();
}

// Live tests call real services, so they run only when requested with --live.
const javascriptTests = findTestFiles(path.join(repositoryRoot, "tests"), ".test.js").filter(
    (testPath) => !testPath.startsWith(liveFolder)
);
const liveTests = findTestFiles(path.join(repositoryRoot, "tests/Integration/Live"), ".test.js");
// The QML runner takes one file per run, so each suite gets its own process and no state carries over.
const qmlTests = findTestFiles(path.join(repositoryRoot, "tests/Integration"), ".test.qml").filter(
    (testPath) => !testPath.startsWith(liveFolder)
);

for (const testPath of javascriptTests) {
    const result = childProcess.spawnSync(process.execPath, [testPath], {
        cwd: repositoryRoot,
        stdio: "inherit"
    });
    if (result.status !== 0) process.exit(result.status || 1);
}

if (process.argv.includes("--live")) {
    for (const testPath of liveTests) {
        const liveTest = childProcess.spawnSync(process.execPath, [testPath], {
            cwd: repositoryRoot,
            stdio: "inherit"
        });
        if (liveTest.status !== 0) process.exit(liveTest.status || 1);
    }
}

function findQt6QmlTestRunner() {
    const candidates = [
        process.env.QML_TEST_RUNNER,
        "qmltestrunner6",
        "/usr/lib/qt6/bin/qmltestrunner",
        "/usr/lib64/qt6/bin/qmltestrunner",
        "qmltestrunner"
    ].filter(Boolean);

    for (const candidate of candidates) {
        const result = childProcess.spawnSync("sh", [
            "-c",
            'command -v -- "$1" || test -x "$1"',
            "runner-check",
            candidate
        ]);
        if (result.status !== 0) continue;

        const runnerPath = candidate.includes("/")
            ? candidate
            : childProcess
                  .spawnSync("sh", ["-c", 'command -v -- "$1"', "runner-path", candidate], { encoding: "utf8" })
                  .stdout.trim();
        const dependencies = childProcess.spawnSync("ldd", [runnerPath], { encoding: "utf8" });
        if (dependencies.status === 0 && /libQt6(?:Core|QuickTest)\.so/.test(dependencies.stdout)) return runnerPath;
    }
    return "";
}

const qmlTestRunner = findQt6QmlTestRunner();
if (!qmlTestRunner) {
    console.error(
        "Qt 6 qmltestrunner was not found. Install the Qt 6 QuickTest runner, or set QML_TEST_RUNNER to its executable path."
    );
    process.exit(1);
}

const testEnvironment = createTestEnvironment();
let qmlResults = [];
let blockedRequests;
let runtimeTest;
let runtimeControl;
let duxControls;
try {
    qmlResults = qmlTests.map((testFile) =>
        childProcess.spawnSync(
            qmlTestRunner,
            ["-input", testFile, "-import", "src/Plugin/QML", "-import", "tests/Helpers/HostModules"],
            {
                cwd: repositoryRoot,
                env: testEnvironment.environment,
                encoding: "utf8",
                maxBuffer: MAXIMUM_OUTPUT_MEBIBYTES * BYTES_PER_MEBIBYTE
            }
        )
    );
    blockedRequests = testEnvironment.blockedRequests();
    if (qmlResults.every((result) => result.status === 0)) {
        runtimeControl = childProcess.spawnSync("qs", ["-p", testEnvironment.nativeControlPath], {
            cwd: repositoryRoot,
            env: { ...testEnvironment.environment, WAYLAND_DISPLAY: undefined, DISPLAY: undefined },
            encoding: "utf8",
            timeout: CONTROL_TIMEOUT_MS,
            maxBuffer: MAXIMUM_OUTPUT_MEBIBYTES * BYTES_PER_MEBIBYTE
        });
        runtimeTest = childProcess.spawnSync("qs", ["-p", testEnvironment.nativeConfigPath], {
            cwd: repositoryRoot,
            env: {
                ...testEnvironment.environment,
                GITHUB_INBOX_TEST_MUTATIONS: "1",
                WAYLAND_DISPLAY: undefined,
                DISPLAY: undefined,
                QML_IMPORT_PATH: path.join(testEnvironment.directory, "modules")
            },
            encoding: "utf8",
            timeout: RUNTIME_TIMEOUT_MS,
            maxBuffer: MAXIMUM_OUTPUT_MEBIBYTES * BYTES_PER_MEBIBYTE
        });
        duxControls = childProcess.spawnSync("qs", ["-p", testEnvironment.nativeDuxPath], {
            cwd: repositoryRoot,
            env: { ...testEnvironment.environment, WAYLAND_DISPLAY: undefined, DISPLAY: undefined },
            encoding: "utf8",
            timeout: DUX_CONTROLS_TIMEOUT_MS,
            maxBuffer: MAXIMUM_OUTPUT_MEBIBYTES * BYTES_PER_MEBIBYTE
        });
        blockedRequests = testEnvironment.blockedRequests();
    }
} finally {
    testEnvironment.dispose();
}

if (blockedRequests) {
    console.error("QML tests attempted an external network command; the request was blocked.");
    process.exit(1);
}

for (const result of qmlResults) if (result.error) throw result.error;
if (duxControls) {
    const output = (duxControls.stdout || "") + (duxControls.stderr || "");
    process.stdout.write(output);
    if (duxControls.status !== 0 || !output.includes("DUX_CONTROLS_PASSED") || nativeWarnings(output).length) {
        console.error("Installed Dux control checks failed.");
        process.exit(1);
    }
}
if (runtimeTest) {
    process.stdout.write(runtimeTest.stdout || "");
    process.stderr.write(runtimeTest.stderr || "");
    if (
        runtimeTest.status !== 0 ||
        !((runtimeTest.stdout || "") + (runtimeTest.stderr || "")).includes("RUNTIME_CHECKS_PASSED")
    ) {
        console.error("Native Quickshell integration checks failed.");
        console.error(
            JSON.stringify({
                status: runtimeTest.status,
                signal: runtimeTest.signal,
                error: runtimeTest.error && runtimeTest.error.message
            })
        );
        process.exit(1);
    }
    const controlOutput = (runtimeControl.stdout || "") + (runtimeControl.stderr || "");
    if (runtimeControl.status !== 0 || !controlOutput.includes("WORKER_CONTROL_PASSED")) {
        console.error("Native worker control fixture did not complete.");
        process.exit(1);
    }
    const knownQtWarning = "qt.core.qobject.connect: QObject::connect(QJSEngine, QtObject): invalid nullptr parameter";
    const reproduced = nativeWarnings(controlOutput).includes(knownQtWarning);
    const runtimeWarnings = nativeWarnings((runtimeTest.stdout || "") + (runtimeTest.stderr || ""));
    if (runtimeWarnings.some((warning) => warning !== knownQtWarning || !reproduced)) {
        console.error("Native integration tests produced unexpected runtime warnings.");
        process.exit(1);
    }
}
let qmlOutput = "";
for (const result of qmlResults) {
    process.stdout.write(result.stdout || "");
    process.stderr.write(result.stderr || "");
    qmlOutput += (result.stdout || "") + "\n" + (result.stderr || "") + "\n";
}
const warnings = unexpectedWarnings(qmlOutput);
if (warnings.length) {
    console.error(`QML tests produced ${warnings.length} unexpected runtime warnings.`);
    process.exit(1);
}
for (const result of qmlResults) {
    if (result.status === null) {
        console.error(
            "QML test runner did not start or exited without a status code." +
                (result.signal ? " Signal: " + result.signal + "." : "")
        );
        process.exit(1);
    }
}
const failedIndex = qmlResults.findIndex((result) => result.status !== 0);
if (failedIndex !== -1) {
    const failedResult = qmlResults[failedIndex];
    // A runner that fails before Qt starts can exit without output; name the test so the failure is not silent.
    if (!((failedResult.stdout || "") + (failedResult.stderr || "")).trim())
        console.error(
            `QML test ${qmlTests[failedIndex]} exited with status ${failedResult.status} and printed no output.`
        );
    process.exit(failedResult.status);
}
process.exit(0);
