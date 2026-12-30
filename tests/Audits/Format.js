// Format project QML, JavaScript, JSON, Markdown, and shell scripts with the same tools as the DevLauncher plugin.
const fs = require("fs");
const path = require("path");
const { createRequire } = require("module");
const { spawnSync } = require("child_process");
const { collect } = require("./Lint");
const { formatQmlStable } = require("./QmlFormatter.js");
const { verifyQml } = require("./QmlVerifier.js");
const root = path.resolve(__dirname, "../..");
const prettierPackage = "prettier";
const shellStyle = ["-i", "4", "-ci"];
// Differences named in a refusal message before the rest are left out.
const SHOWN_DIFFERENCE_COUNT = 3;

// Find the Prettier executable that npm exec places on PATH, so the plugin needs no local Prettier install.
function findPrettier() {
    for (const directory of (process.env.PATH || "").split(path.delimiter)) {
        const executable = path.join(directory, "prettier");
        if (fs.existsSync(executable)) return createRequire(fs.realpathSync(executable))("prettier");
    }
    throw new Error("Run: npm exec --yes --package=" + prettierPackage + " -- node tests/Audits/Format.js");
}

// Protect QML directives as comments while Prettier formats the JavaScript body, then restore them verbatim.
async function formatJavaScript(file, prettier, options) {
    const directives = [];
    const prepared = fs.readFileSync(file, "utf8").replace(/^\.(?:pragma|import)\b[^\n]*/gm, (directive) => {
        directives.push(directive);
        return "// QML_FORMAT_DIRECTIVE_" + (directives.length - 1);
    });
    const formatted = await prettier.format(prepared, { ...options, parser: "babel" });
    return formatted.replace(/^\/\/ QML_FORMAT_DIRECTIVE_(\d+)[\t ]*$/gm, (_match, index) => directives[Number(index)]);
}

// Format a JSON or Markdown file with Prettier, choosing the parser from the file name.
async function formatData(file, prettier, options) {
    return prettier.format(fs.readFileSync(file, "utf8"), { ...options, filepath: file });
}

// Format one QML file with qmlformat, and refuse the result when a meaning-bearing part of the file would change.
function formatQml(file) {
    const source = fs.readFileSync(file, "utf8");
    const formatted = formatQmlStable(file, source);
    const differences = verifyQml(source, formatted);
    if (differences.length)
        throw new Error(
            "QML formatting refused for " +
                path.relative(root, file) +
                ": " +
                differences.slice(0, SHOWN_DIFFERENCE_COUNT).join(" | ")
        );
    return formatted;
}

// Format one shell script with shfmt, which changes layout only and keeps the script's meaning.
function formatShell(file) {
    const result = spawnSync("shfmt", shellStyle, { input: fs.readFileSync(file, "utf8"), encoding: "utf8" });
    if (result.error) throw new Error("shfmt is required on PATH: python3 -m pip install --user shfmt-py");
    if (result.status !== 0) throw new Error(path.relative(root, file) + ": " + result.stderr.trim());
    return result.stdout;
}

// Gather every result before writing; --check reports differences without modifying source files.
async function main() {
    if (process.argv.slice(2).some((argument) => argument !== "--check"))
        throw new Error("Usage: node tests/Audits/Format.js [--check]");
    const checkOnly = process.argv.includes("--check");
    const prettier = findPrettier();
    const prettierOptions = JSON.parse(fs.readFileSync(path.join(root, ".prettierrc.json"), "utf8"));
    const qmlFiles = ["src", "tests"].flatMap((directory) => collect(path.join(root, directory), ".qml"));
    const jsFiles = ["src", "tests"].flatMap((directory) =>
        [".js", ".mjs"].flatMap((suffix) => collect(path.join(root, directory), suffix))
    );
    const dataFiles = [
        ...fs
            .readdirSync(root)
            .filter((name) => /\.(?:json|md)$/.test(name))
            .map((name) => path.join(root, name)),
        ...["docs", "src", "tests", ".vscode"].flatMap((directory) =>
            [".json", ".md"].flatMap((suffix) => collect(path.join(root, directory), suffix))
        )
    ];
    const shellFiles = ["src", "support", "tests"].flatMap((directory) => collect(path.join(root, directory), ".sh"));
    const results = new Map();
    const failures = [];
    // One file that cannot be formatted safely is reported and left unchanged, while the other files still format.
    async function attempt(file, format) {
        try {
            results.set(file, await format(file));
        } catch (error) {
            failures.push(error.message);
        }
    }
    for (const file of qmlFiles) await attempt(file, formatQml);
    for (const file of jsFiles) await attempt(file, (name) => formatJavaScript(name, prettier, prettierOptions));
    for (const file of dataFiles) await attempt(file, (name) => formatData(name, prettier, prettierOptions));
    for (const file of shellFiles) await attempt(file, formatShell);
    let changed = 0;
    for (const [file, formatted] of results) {
        if (fs.readFileSync(file, "utf8") === formatted) continue;
        changed++;
        if (checkOnly) console.error(path.relative(root, file));
        else fs.writeFileSync(file, formatted);
    }
    for (const message of failures) console.error(message);
    const total = qmlFiles.length + jsFiles.length + dataFiles.length + shellFiles.length;
    console.log(
        `Format: ${total} files (${qmlFiles.length} QML, ${jsFiles.length} JavaScript, ${dataFiles.length} JSON and Markdown, ${shellFiles.length} shell); ${changed} ${checkOnly ? "need formatting" : "formatted"}; ${failures.length} refused.`
    );
    if (failures.length || (checkOnly && changed)) process.exitCode = 1;
}

main().catch((error) => {
    console.error(error.message);
    process.exitCode = 1;
});
