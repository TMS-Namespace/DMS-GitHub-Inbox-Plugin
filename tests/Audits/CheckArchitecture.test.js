// CheckArchitecture.test.js - guards against the template comments removed during the source audit.

"use strict";

const assert = require("node:assert/strict");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const { checkArchitecture, commentErrors, unboundDependencyFailures } = require("./CheckArchitecture");

const template = "Build a provider-specific destination from validated subject data.";
for (const prefix of ["// ", "    // ", "/// ", " * ", "/* "])
    assert.equal(commentErrors(prefix + template).length, 1, prefix);
assert.equal(commentErrors("/* " + template + " */").length, 1);
assert.equal(
    commentErrors("// Decode only recognized response fields while preserving notification context.").length,
    1
);
assert.equal(commentErrors("// Keep optimistic mutation state separate from confirmed server state.").length, 1);
assert.match(commentErrors("// Header\r\n// " + template)[0], /line 2:/);
assert.deepEqual(commentErrors("const fixture = " + JSON.stringify("// " + template) + ";"), []);
const accurateComment = "// Remove a failed download only when its path lies under the avatar cache directory.";
assert.deepEqual(commentErrors(accurateComment + "\n" + accurateComment), []);
assert.doesNotThrow(checkArchitecture);

// Dependency bindings: a null-default dependency that a component reads must be bound wherever it is created.
const fixtureRoot = fs.mkdtempSync(path.join(os.tmpdir(), "dependency-bindings-"));
const writeQml = (relative, text) => {
    const filename = path.join(fixtureRoot, "src/Plugin/QML", relative);
    fs.mkdirSync(path.dirname(filename), { recursive: true });
    fs.writeFileSync(filename, text);
};
writeQml(
    "Services/Reader.qml",
    [
        "Item {",
        "    property var api: null",
        "    property var parts: null",
        "    function run() { return api.run(); }",
        "    Thing {",
        "        property var inner: null",
        "    }",
        "}",
        ""
    ].join("\n")
);
// Bound by the component's own id, so the component owns the value and nothing is missing.
writeQml(
    "Services/Relay.qml",
    [
        "Item {",
        "    property var target: null",
        "    function send() { return target.send(); }",
        "    Loader {",
        "        onItemChanged: owner.target = item",
        "    }",
        "}",
        ""
    ].join("\n")
);
writeQml(
    "Views/Screen.qml",
    [
        "Item {",
        "    Reader {",
        "        id: missingApi",
        "    }",
        "    Reader {",
        "        api: provider",
        "    }",
        "    Relay {",
        "    }",
        "    Services.Reader {",
        "        id: qualifiedMissing",
        "    }",
        "}",
        ""
    ].join("\n")
);
const fixtureFailures = unboundDependencyFailures(fixtureRoot);
assert.deepEqual(fixtureFailures, [
    "src/Plugin/QML/Views/Screen.qml creates Reader without binding api, which src/Plugin/QML/Services/Reader.qml reads.",
    "src/Plugin/QML/Views/Screen.qml creates Reader without binding api, which src/Plugin/QML/Services/Reader.qml reads."
]);
fs.rmSync(fixtureRoot, { recursive: true, force: true });
assert.deepEqual(unboundDependencyFailures(path.resolve(__dirname, "../..")), []);

console.log("Comment audit checks passed");
console.log("Dependency binding checks passed");
