// TestStructure.test.js - keeps every test named <tested file>.test.<extension> and placed beside the source it checks.

"use strict";

const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");

const root = path.resolve(__dirname, "../..");

// Return every file under a folder, as repository-relative paths in a stable order.
function listFiles(folder) {
    const found = [];
    for (const entry of fs.readdirSync(path.join(root, folder), { withFileTypes: true })) {
        const relative = path.posix.join(folder, entry.name);
        if (entry.isDirectory()) found.push(...listFiles(relative));
        else found.push(relative);
    }
    return found.sort();
}

// Return the tested name of a test file: its base name without the .test.js or .test.qml suffix.
function testedName(testFile) {
    return path.posix.basename(testFile).replace(/\.test\.(js|qml)$/, "");
}

// A source file matches when its base name, before the first dot, is the tested name; a folder matches by its name.
function hasSourceNamed(folder, name, recursive) {
    const absolute = path.join(root, folder);
    if (!fs.existsSync(absolute)) return false;
    for (const entry of fs.readdirSync(absolute, { withFileTypes: true })) {
        if (/\.test\./.test(entry.name)) continue;
        if (entry.name.split(".")[0] === name) return true;
        if (recursive && entry.isDirectory() && hasSourceNamed(path.posix.join(folder, entry.name), name, true))
            return true;
    }
    return false;
}

// Each test folder mirrors one source folder. Live provider tests are matched anywhere under their provider.
function sourceFolderFor(testFile) {
    const mappings = [
        ["tests/Unit/Helpers/", "tests/Helpers/", false],
        ["tests/Audits/", "tests/Audits/", false],
        ["tests/Unit/Plugin/JS/", "src/Plugin/JS/", false],
        ["tests/Unit/Providers/", "src/Providers/", false],
        ["tests/Integration/Plugin/QML/", "src/Plugin/QML/", false],
        ["tests/Integration/Providers/", "src/Providers/", false],
        ["tests/Integration/support/", "support/", false],
        ["tests/Integration/Live/Providers/", "src/Providers/", true]
    ];
    for (const [testFolder, sourceFolder, recursive] of mappings)
        if (testFile.startsWith(testFolder)) {
            const relativeFolder = path.posix.dirname(testFile).slice(testFolder.length);
            return { folder: path.posix.join(sourceFolder, relativeFolder), recursive };
        }
    return null;
}

// Every test file under the tests folder is a .test.js or .test.qml file, and no older tst_ names remain.
function checkTestNames() {
    for (const file of listFiles("tests")) {
        const base = path.posix.basename(file);
        assert.ok(!base.startsWith("tst_"), file + " still uses the older tst_ prefix");
        if (file.startsWith("tests/Unit/") || file.startsWith("tests/Integration/")) {
            if (/\.(js|qml)$/.test(base))
                assert.ok(/\.test\.(js|qml)$/.test(base), file + " must use the .test.js or .test.qml suffix");
        }
    }
}

// Every test is placed beside the source file or folder it checks, so a reader finds the source from the test path.
function checkTestPlacement() {
    const testFiles = [
        ...listFiles("tests/Unit"),
        ...listFiles("tests/Integration"),
        ...listFiles("tests/Audits")
    ].filter((file) => /\.test\.(js|qml)$/.test(file));
    for (const testFile of testFiles) {
        // This audit checks the test tree itself, so it has no source file of its own.
        if (testFile === "tests/Audits/TestStructure.test.js") continue;
        const mapping = sourceFolderFor(testFile);
        assert.ok(mapping, testFile + " is not in a known test folder");
        // A test named after its whole folder, such as Scripts.test.js, checks that folder.
        if (path.posix.basename(mapping.folder) === testedName(testFile)) continue;
        assert.ok(
            hasSourceNamed(mapping.folder, testedName(testFile), mapping.recursive),
            testFile + " has no source named " + testedName(testFile) + " under " + mapping.folder
        );
    }
}

// Helper files are not tests: nothing in tests/Helpers may carry the .test suffix.
function checkHelpersAreNotTests() {
    for (const file of listFiles("tests/Helpers"))
        assert.ok(!/\.test\./.test(path.posix.basename(file)), file + " is a helper and must not be a test");
}

checkTestNames();
checkTestPlacement();
checkHelpersAreNotTests();
console.log("Test structure checks passed");
