// CheckArchitecture.js - static checks for module boundaries required by the project.

"use strict";

const fs = require("node:fs");
const path = require("node:path");
const { contractErrors } = require("./CheckHostContracts");
const { findDmsSource } = require("../Helpers/FindDmsSource");

const root = path.resolve(__dirname, "../..");

// The longest JavaScript module the architecture check accepts, in lines.
const MAXIMUM_JAVASCRIPT_MODULE_LINES = 900;

// Reject the known template sentences found during the comment audit; semantic accuracy still needs review.
const genericCommentTemplates = new Set([
    "Build a provider-specific destination from validated subject data.",
    "Decode only recognized response fields while preserving notification context.",
    "Check the relevant invariants before dependent work can proceed.",
    "Retain recognized author data while deduplicating candidates and resources.",
    "Apply the owning module's rules before exposing data to dependent components.",
    "Handle this workflow result at the ownership boundary and preserve failure visibility.",
    "Publish changed state through the owning component so consumers observe one coherent update.",
    "Coordinate storage and resource work through this owner rather than from visual components.",
    "Read the owner's current data without initiating unrelated background work.",
    "Keep optimistic mutation state separate from confirmed server state.",
    "Keep queued work bounded and discard requests that no longer belong to the active state.",
    "Discard obsolete work through the owning component so unrelated state is preserved.",
    "Coalesce pending work before its owning timer or bounded processor runs.",
    "Restore idle state and invalidate work belonging to an obsolete generation.",
    "Construct an independent value implementing this module's public contract.",
    "Deduplicate a candidate before adding it to the bounded result set."
]);

// Report known boilerplate in standalone comment lines, not in code strings used by fixtures.
function commentErrors(source) {
    const failures = [];
    for (const [index, line] of source.split(/\r?\n/).entries()) {
        const comment = line.match(/^\s*(?:\/\/\/?|\/\*+|\*)\s*(.*?)\s*(?:\*\/)?$/);
        if (comment && genericCommentTemplates.has(comment[1]))
            failures.push(`line ${index + 1}: replace generic template text with a function-specific comment.`);
    }
    return failures;
}

function stripComments(source) {
    return source.replace(/\/\*[\s\S]*?\*\//g, "").replace(/^[ \t]*\/\/.*$/gm, "");
}

function checkArchitecture() {
    const failures = [];
    const topLevelEntries = new Set(fs.readdirSync(root));
    for (const directory of ["images", "support", "src", "tests"])
        if (!topLevelEntries.has(directory)) failures.push(`Missing lowercase top-level directory: ${directory}`);
    for (const oldCaseDirectory of ["Images", "Support", "JS", "QML", "js", "qml"])
        if (topLevelEntries.has(oldCaseDirectory))
            failures.push(`Use the lowercase directory name instead of ${oldCaseDirectory}.`);

    const contractDirectories = ["src/Plugin/QML/Contracts"];
    for (const directory of contractDirectories) {
        for (const filename of fs.readdirSync(path.join(root, directory)).filter((name) => name.endsWith(".qml"))) {
            const source = stripComments(fs.readFileSync(path.join(root, directory, filename), "utf8"));
            if (/\bfunction\s+[A-Za-z_$][\w$]*\s*\(/.test(source))
                failures.push(`${directory}/${filename} contains behavior; contracts must only hold typed data.`);
        }
    }

    const statefulServiceNames = [
        "ApiCallStats.qml",
        "AvatarPreloader.qml",
        "CacheCoordinator.qml",
        "InboxOperations.qml",
        "PluginCache.qml",
        "ResourceRepository.qml",
        "SecretStore.qml"
    ];
    // Services live in subfolders, so the check looks for each stateful type by file name anywhere under Services.
    const serviceFileNames = collectFiles(path.join(root, "src/Plugin/QML/Services"), ".qml").map((filename) =>
        path.basename(filename)
    );
    const helperFileNames = collectFiles(path.join(root, "src/Plugin/QML/Helpers"), ".qml").map((filename) =>
        path.basename(filename)
    );
    for (const filename of statefulServiceNames) {
        if (helperFileNames.includes(filename))
            failures.push(
                `src/Plugin/QML/Helpers/${filename} owns shared state; stateful components belong in src/Plugin/QML/Services.`
            );
        if (!serviceFileNames.includes(filename))
            failures.push(
                `src/Plugin/QML/Services/${filename} is missing; this stateful component belongs in src/Plugin/QML/Services.`
            );
    }

    const qmlRoot = path.join(root, "src/Plugin/QML");
    const providersRoot = path.join(root, "src/Providers");
    const qmlFiles = collectFiles(qmlRoot, ".qml").concat(collectFiles(providersRoot, ".qml"));
    const javascriptFiles = [".js", ".mjs"].flatMap((suffix) =>
        collectFiles(path.join(root, "src/Plugin/JS"), suffix).concat(collectFiles(providersRoot, suffix))
    );
    // Root manifests expose all types, so also check type usage through those broad imports.
    const viewTypes = collectFiles(path.join(qmlRoot, "Views"), ".qml").map((filename) =>
        path.basename(filename, ".qml")
    );
    for (const filename of qmlFiles) {
        const relativePath = path.relative(qmlRoot, filename);
        const source = stripComments(fs.readFileSync(filename, "utf8"));
        if (
            relativePath.startsWith("Views/") &&
            /\b(?:Process|WorkerScript)\s*\{|\.enqueueAuthorFetch\s*\(/.test(source)
        )
            failures.push(`${relativePath} performs background work; views must delegate it to services.`);
        if (/\bimport\s+qs\.Widgets\b|\bDank[A-Z]\w*\s*\{/.test(source))
            failures.push(`${relativePath} must use the current DCommon widget module and D* names.`);
        if (/\bnotify-send\b/.test(source))
            failures.push(`${relativePath} must use built-in dms notify rather than libnotify.`);
        if (
            relativePath.startsWith("Views/") &&
            /\b(?:Flickable|ListView|GridView|ScrollBar|Button|TextField|Slider|Switch|ComboBox|ToolTip)\s*\{/.test(
                source
            )
        )
            failures.push(`${relativePath} must use shared Dux controls instead of raw Qt controls.`);
        if (/^(?:Contracts|Services|Helpers|BackgroundWorkers)\//.test(relativePath)) {
            for (const typeName of viewTypes)
                if (new RegExp(`\\b${typeName}\\s*\\{`).test(source))
                    failures.push(`${relativePath} instantiates view ${typeName}; lower layers cannot own views.`);
            if (/\bimport\s+["'][^"']*Views(?:\/|["'])/.test(source))
                failures.push(`${relativePath} imports the view layer.`);
        }
    }
    // Audit doubles against installed DMS module locations when the host is available.
    const hostRoot = findDmsSource();
    if (fs.existsSync(hostRoot)) {
        const doublesRoot = path.join(root, "tests/Helpers/HostModules/qs");
        for (const filename of collectFiles(doublesRoot, ".qml")) {
            const relativePath = path.relative(doublesRoot, filename);
            if (!fs.existsSync(path.join(hostRoot, relativePath)))
                failures.push(`Host double ${relativePath} does not exist in the installed DMS module.`);
            else if (!relativePath.startsWith("Common/")) {
                const errors = contractErrors(
                    fs.readFileSync(path.join(hostRoot, relativePath), "utf8") +
                        (relativePath === "DCommon/Widgets/DActionButton.qml"
                            ? "\n" + fs.readFileSync(path.join(hostRoot, "DCommon/Widgets/StyledButton.qml"), "utf8")
                            : ""),
                    fs.readFileSync(filename, "utf8")
                );
                for (const error of errors) failures.push(`${relativePath}: ${error}`);
            }
        }
    }
    for (const filename of javascriptFiles) {
        const source = fs.readFileSync(filename, "utf8");
        if (!source.startsWith("//")) failures.push(`${path.relative(root, filename)} needs a role header.`);
        if (/throw\s+(?:new\s+Error\b|["'])/.test(stripComments(source)))
            failures.push(`${path.relative(root, filename)} must throw PluginError rather than an untyped exception.`);
        const lineCount = fs.readFileSync(filename, "utf8").split(/\r?\n/).length;
        if (lineCount > MAXIMUM_JAVASCRIPT_MODULE_LINES)
            failures.push(
                `${path.relative(root, filename)} is ${lineCount} lines; JavaScript modules must not exceed ${MAXIMUM_JAVASCRIPT_MODULE_LINES} lines.`
            );
    }
    for (const filename of [...qmlFiles, ...javascriptFiles]) {
        const source = fs.readFileSync(filename, "utf8");
        for (const failure of commentErrors(source)) failures.push(`${path.relative(root, filename)}: ${failure}`);
        const lines = source.split(/\r?\n/);
        for (let index = 0; index < lines.length; index++)
            if (/^\s*function\s+\w+\s*\(/.test(lines[index]) && !/^\s*(?:\/\/|\*|\/\*)/.test(lines[index - 1] || ""))
                failures.push(`${path.relative(root, filename)}:${index + 1}: document the named function's contract.`);
    }

    const directLogging = qmlFiles.filter((filename) =>
        /\bconsole\.(?:log|info|warn|error|debug)\s*\(/.test(stripComments(fs.readFileSync(filename, "utf8")))
    );
    if (directLogging.length)
        failures.push(
            `QML logging must use PluginLogger: ${directLogging.map((file) => path.relative(root, file)).join(", ")}`
        );

    const directJavaScriptLogging = javascriptFiles.filter((filename) =>
        /\bconsole\.(?:log|info|warn|error|debug)\s*\(/.test(stripComments(fs.readFileSync(filename, "utf8")))
    );
    if (directJavaScriptLogging.length)
        failures.push(
            `JavaScript modules must not log: ${directJavaScriptLogging.map((file) => path.relative(root, file)).join(", ")}`
        );

    const abbreviatedCatchBindings = javascriptFiles.filter((filename) =>
        /\bcatch\s*\(\s*(?:e|err)\s*\)/.test(stripComments(fs.readFileSync(filename, "utf8")))
    );
    if (abbreviatedCatchBindings.length)
        failures.push(
            `Use a descriptive exception binding: ${abbreviatedCatchBindings.map((file) => path.relative(root, file)).join(", ")}`
        );

    // Only the provider-selection singleton may import a provider's entry point; every other host file talks to ProvidersManager.
    const providerImportFiles = qmlFiles
        .concat(javascriptFiles)
        .filter((filename) => !filename.startsWith(providersRoot));
    const providerImports = providerImportFiles.filter((filename) => {
        const source = stripComments(fs.readFileSync(filename, "utf8"));
        return (
            /\bimport\s+["'][^"']*\/Providers\//.test(source) &&
            !filename.endsWith("/src/Plugin/QML/Services/HostServices/ProvidersManager.qml")
        );
    });
    if (providerImports.length)
        failures.push(
            `Only ProvidersManager may import a provider: ${providerImports.map((file) => path.relative(root, file)).join(", ")}`
        );

    // A provider's files may depend on its own folder and the shared contracts and helpers, never on the host's views or services.
    const providerInternalImports = collectFiles(providersRoot, ".qml")
        .concat(collectFiles(providersRoot, ".js"))
        .filter((filename) => {
            const source = stripComments(fs.readFileSync(filename, "utf8"));
            return (
                /\bimport\s+["'][^"']*\/QML\/(?:Views|Services|BackgroundWorkers|Helpers)\b/.test(source) ||
                /\b(?:Qt\.include|\.import)\s*\(?\s*["'][^"']*\/(?:QML\/(?:Views|Services|BackgroundWorkers|Helpers))\//.test(
                    source
                )
            );
        });
    if (providerInternalImports.length)
        failures.push(
            `Provider files may not import host views, services, workers or helpers: ${providerInternalImports.map((file) => path.relative(root, file)).join(", ")}`
        );

    // Command construction belongs to providers, so no host file spells out a curl or GitHub request.
    const hostRequestFiles = qmlFiles.concat(javascriptFiles).filter((filename) => !filename.startsWith(providersRoot));
    const hostRequestBuilders = hostRequestFiles.filter((filename) =>
        /\bcurl\s+-|\[\s*["']curl["']\s*,/.test(stripComments(fs.readFileSync(filename, "utf8")))
    );
    if (hostRequestBuilders.length)
        failures.push(
            `Host files must not build provider requests: ${hostRequestBuilders.map((file) => path.relative(root, file)).join(", ")}`
        );

    // Provider vocabulary stays inside src/Providers; the host keeps only the plugin's own identity strings.
    const pluginIdentityStrings = [
        "GitHub Inbox",
        "GitHubInbox",
        "dms-github-inbox-plugin",
        "githubInbox",
        "githubTokenStorage",
        "githubToken"
    ];
    // The composition root and the provider identifier enum are the only host files that name a provider.
    const providerRegistrationFiles = [
        path.join(root, "src/Plugin/QML/Services/HostServices/ProvidersManager.qml"),
        path.join(root, "src/Plugin/JS/Contracts/ProviderType.js")
    ];
    const providerVocabularyLeaks = [];
    for (const filename of hostRequestFiles.filter((file) => !providerRegistrationFiles.includes(file))) {
        const lines = stripComments(fs.readFileSync(filename, "utf8")).split(/\r?\n/);
        lines.forEach((line, index) => {
            let remaining = line;
            for (const identity of pluginIdentityStrings) remaining = remaining.split(identity).join("");
            if (/github/i.test(remaining))
                providerVocabularyLeaks.push(`${path.relative(root, filename)}:${index + 1}`);
        });
    }
    if (providerVocabularyLeaks.length)
        failures.push(`Provider vocabulary must stay in src/Providers: ${providerVocabularyLeaks.join(", ")}`);

    failures.push(...unboundDependencyFailures(root));

    if (failures.length) throw new Error(failures.join("\n"));
    return [
        "contracts contain data only",
        "source layout and view dependencies respect layer boundaries",
        "views delegate background work to services",
        "named function contracts and source headers are documented",
        "known generic template comments are rejected",
        "host doubles match installed module locations when available",
        "JavaScript module size is bounded",
        "QML logging is centralized",
        "JavaScript modules do not log directly",
        "exception bindings are descriptive",
        "provider entry points are imported only by ProvidersManager",
        "provider files stay inside their own folder and the shared contracts",
        "host files build no provider requests",
        "host files use no provider vocabulary beyond plugin identity",
        "every dependency a component reads is bound wherever the component is created"
    ];
}

// A dependency is a `property var NAME: null` that the component reads through NAME and never assigns itself.
// Reading it before the owner binds it throws, so each product instance of that component must bind NAME.
const nullDependencyPattern = /^\s*property\s+var\s+([A-Za-z_]\w*)\s*:\s*null\s*$/;

// Names of the component's own `property var NAME: null` declarations; nested objects keep their own properties.
function topLevelNullProperties(source) {
    const names = [];
    let depth = 0;
    for (const line of source.split("\n")) {
        if (depth === 1) {
            const declaration = nullDependencyPattern.exec(line);
            if (declaration) names.push(declaration[1]);
        }
        for (const character of line) {
            if (character === "{") depth++;
            if (character === "}") depth--;
        }
    }
    return names;
}

// Return the source text of each object literal created as `TypeName { ... }`, including qualified names.
function instanceBlocks(source, typeName) {
    const blocks = [];
    const opening = new RegExp(`(?<![\\w])(?:[A-Za-z_]\\w*\\.)*${typeName}\\s*\\{`, "g");
    for (const match of source.matchAll(opening)) {
        let depth = 0;
        for (let index = match.index + match[0].length - 1; index < source.length; index++) {
            if (source[index] === "{") depth++;
            if (source[index] === "}") depth--;
            if (depth === 0) {
                blocks.push(source.slice(match.index, index + 1));
                break;
            }
        }
    }
    return blocks;
}

// Report each product instance that creates a component without binding one of its null-default dependencies.
function unboundDependencyFailures(projectRoot) {
    const roots = ["src/Plugin/QML", "src/Providers"]
        .map((directory) => path.join(projectRoot, directory))
        .filter((directory) => fs.existsSync(directory));
    const sources = new Map(
        roots
            .flatMap((directory) => collectFiles(directory, ".qml"))
            .map((filename) => [filename, stripComments(fs.readFileSync(filename, "utf8"))])
    );
    const failures = [];
    for (const [filename, source] of sources) {
        const typeName = path.basename(filename, ".qml");
        for (const name of topLevelNullProperties(source)) {
            // Assignments through an id (`fetcher.parserWorker = item`) count too: the component owns that value.
            const reads = new RegExp(`\\b${name}\\.\\w`).test(source);
            const assigns = new RegExp(`(?<![\\w$])${name}\\s*=(?!=)`).test(source);
            if (!reads || assigns) continue;
            for (const [instanceFile, instanceSource] of sources) {
                for (const block of instanceBlocks(instanceSource, typeName)) {
                    if (new RegExp(`^\\s*${name}\\s*:`, "m").test(block)) continue;
                    failures.push(
                        `${path.relative(projectRoot, instanceFile)} creates ${typeName} without binding ${name}, which ${path.relative(projectRoot, filename)} reads.`
                    );
                }
            }
        }
    }
    return failures;
}

function collectFiles(directory, suffix) {
    return fs.readdirSync(directory, { withFileTypes: true }).flatMap((entry) => {
        const filename = path.join(directory, entry.name);
        return entry.isDirectory() ? collectFiles(filename, suffix) : entry.name.endsWith(suffix) ? [filename] : [];
    });
}

module.exports = { checkArchitecture, commentErrors, unboundDependencyFailures };

if (require.main === module) {
    try {
        console.log(`Architecture: ${checkArchitecture().join("; ")}.`);
    } catch (error) {
        console.error(error.message);
        process.exitCode = 1;
    }
}
