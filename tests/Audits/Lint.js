// Run the editor's Qt 6 QML diagnostics, parse every JavaScript file, and check shell scripts and jq filters; no npm packages or network calls are needed.
const fs = require("fs");
const path = require("path");
const os = require("os");
const vm = require("vm");
const { spawn, spawnSync } = require("child_process");
const { pathToFileURL, fileURLToPath } = require("url");
const { prepareQmlImports, qmlImportPaths } = require("./PrepareQmlImports");

const { checkProviders } = require("./CheckProviders");
const { checkQmldir } = require("./CheckQmldir");
const { checkArchitecture } = require("./CheckArchitecture");
const { auditCodeRequirements, reportRequirementFailures } = require("./CheckCodeRequirements");

const root = path.resolve(__dirname, "../..");

// Time allowed for the editor's language server --help probe, in milliseconds.
const PROBE_TIMEOUT_MS = 5000;
// Time allowed for every file's diagnostics to arrive, in milliseconds.
const DIAGNOSTICS_TIMEOUT_MS = 90000;
// Quiet time after the last file's diagnostics before the check settles, in milliseconds.
const DIAGNOSTICS_SETTLE_MS = 2000;
// Characters of language server error output kept for a timeout report, and the most kept in the buffer.
const STDERR_REPORT_LENGTH = 1500;
const STDERR_BUFFER_LENGTH = 6000;
// Blank line that ends the header block of a language server message.
const HEADER_TERMINATOR = "\r\n\r\n";

// List source and test files without traversing symlinked editor imports.
function collect(directory, suffix) {
    return fs
        .readdirSync(directory, { withFileTypes: true })
        .flatMap((entry) => {
            const file = path.join(directory, entry.name);
            // Generated Quickshell overlays in lint-imports are rebuilt by PrepareQmlImports and are not project source.
            if (entry.isDirectory()) return entry.name === "lint-imports" ? [] : collect(file, suffix);
            return entry.name.endsWith(suffix) ? [file] : [];
        })
        .sort();
}

// Use the same language server as the editor, or an explicitly supplied Qt installation.
function findLanguageServer() {
    if (process.env.QMLLS) return process.env.QMLLS;
    const configHome = process.env.XDG_CONFIG_HOME || path.join(os.homedir(), ".config");
    const candidates = ["qmlls", "/usr/lib64/qt6/bin/qmlls", "/usr/lib/qt6/bin/qmlls"];
    for (const editor of ["Code", "Code - Insiders", "VSCodium", "Code - OSS"])
        candidates.push(path.join(configHome, editor, "User/globalStorage/theqtcompany.qt-qml/qmlls/files/qmlls"));
    for (const executable of candidates) {
        const result = spawnSync(executable, ["--help"], { encoding: "utf8", timeout: PROBE_TIMEOUT_MS });
        if (result.status === 0 && /QML languageserver/.test(result.stdout)) return executable;
    }
    throw new Error(
        "Qt 6 qmlls was not found. Install the Qt QML editor extension or set QMLLS to its executable path."
    );
}

// QML's .pragma/.import directives are valid library syntax, not ordinary JavaScript expressions.
function checkJavaScript(files) {
    let failed = 0;
    for (const file of files) {
        let source = fs.readFileSync(file, "utf8");
        try {
            if (file.startsWith(path.join(root, "src") + path.sep)) {
                source = source.replace(/^[ \t]*\.(?:pragma|import)\b[^\n]*/gm, (directive) => {
                    if (!/^[ \t]*\.pragma library[ \t]*$/.test(directive)) {
                        const imported = /^[ \t]*\.import "([^"]+)" as \w+[ \t]*$/.exec(directive);
                        if (!imported || !fs.existsSync(path.resolve(path.dirname(file), imported[1])))
                            throw new SyntaxError(
                                `${path.relative(root, file)}: invalid QML JavaScript directive: ${directive.trim()}`
                            );
                    }
                    return directive.replace(/[^\n]/g, " ");
                });
            }
            source = source
                .replace(/^import \* as (\w+) from "([^"]+)";?\s*$/gm, (_match, alias, dependency) => {
                    if (!fs.existsSync(path.resolve(path.dirname(file), dependency)))
                        throw new SyntaxError("Missing module dependency: " + dependency);
                    return "";
                })
                .replace(/^export (?=(?:function|class|const|let|var)\b)/gm, "");
            new vm.Script(source, { filename: path.relative(root, file) });
        } catch (error) {
            failed++;
            console.error(error.stack);
        }
    }
    return failed;
}

// Check each shell script with bash's own parser and shellcheck, and each jq filter by compiling it; a missing tool is a failure.
function checkShellAndJq(shellFiles, jqFiles) {
    let failed = 0;
    for (const file of shellFiles) {
        const relative = path.relative(root, file);
        const parse = spawnSync("bash", ["-n", file], { encoding: "utf8" });
        if (parse.status !== 0) {
            failed++;
            console.error(`${relative}: bash syntax error: ${parse.stderr.trim()}`);
        }
        const lint = spawnSync("shellcheck", ["--shell=bash", "--severity=style", file], { encoding: "utf8" });
        if (lint.error) {
            console.error("shellcheck is required on PATH: python3 -m pip install --user shellcheck-py");
            process.exit(1);
        }
        if (lint.status !== 0) {
            failed++;
            console.error(`${relative}: shellcheck reported findings:\n${lint.stdout}${lint.stderr}`);
        }
    }
    for (const file of jqFiles) {
        // An empty input runs nothing, so a zero exit status means the filter compiled.
        const compile = spawnSync("jq", ["-f", file], { input: "", encoding: "utf8" });
        if (compile.error) {
            console.error("jq is required on PATH: install the jq package");
            process.exit(1);
        }
        if (compile.status !== 0) {
            failed++;
            console.error(`${path.relative(root, file)}: jq filter does not compile: ${compile.stderr.trim()}`);
        }
    }
    return failed;
}

// Collect diagnostics from all opened QML documents, including files with an empty diagnostic list.
function checkQml(executable, files) {
    return new Promise((resolve, reject) => {
        const importPaths = [
            prepareQmlImports(),
            ...qmlImportPaths(),
            root,
            path.join(root, "tests/Helpers/HostModules")
        ];
        const server = spawn(
            executable,
            ["--no-cmake-calls", ...importPaths.flatMap((directory) => ["-I", directory])],
            { cwd: root }
        );
        const diagnostics = new Map();
        const expected = new Set(files.map((file) => pathToFileURL(file).href));
        let buffer = Buffer.alloc(0),
            stderr = "",
            settled = false,
            settleTimer;
        const deadline = setTimeout(
            () =>
                finish(
                    new Error(
                        `QML diagnostics timed out: ${diagnostics.size}/${files.length} files reported.\n${stderr.slice(-STDERR_REPORT_LENGTH)}`
                    )
                ),
            DIAGNOSTICS_TIMEOUT_MS
        );

        // Frame one JSON-RPC request or response on the language server's standard input.
        function send(message) {
            if (server.stdin.destroyed) return;
            const body = Buffer.from(JSON.stringify({ jsonrpc: "2.0", ...message }));
            server.stdin.write(`Content-Length: ${body.length}\r\n\r\n`);
            server.stdin.write(body);
        }

        // Stop the server and settle the lint run exactly once, including startup and protocol errors.
        function finish(error) {
            if (settled) return;
            settled = true;
            clearTimeout(deadline);
            clearTimeout(settleTimer);
            server.kill();
            if (error) {
                reject(error);
                return;
            }
            let count = 0;
            for (const file of files) {
                for (const diagnostic of diagnostics.get(pathToFileURL(file).href) || []) {
                    if (diagnostic.severity && diagnostic.severity > 2) continue;
                    count++;
                    const location = diagnostic.range.start;
                    console.error(
                        `${path.relative(root, file)}:${location.line + 1}:${location.character + 1}: ${diagnostic.message.trim()}`
                    );
                }
            }
            resolve(count);
        }

        // Initialize the project, then wait until each document has been analyzed and updates have settled.
        function receive(message) {
            if (message.id === 1 && !message.method) {
                if (message.error) {
                    finish(new Error(message.error.message));
                    return;
                }
                send({ method: "initialized", params: {} });
                for (const file of files)
                    send({
                        method: "textDocument/didOpen",
                        params: {
                            textDocument: {
                                uri: pathToFileURL(file).href,
                                languageId: "qml",
                                version: 1,
                                text: fs.readFileSync(file, "utf8")
                            }
                        }
                    });
            } else if (message.method === "textDocument/publishDiagnostics") {
                const uri = pathToFileURL(fileURLToPath(message.params.uri)).href;
                if (!expected.has(uri)) return;
                diagnostics.set(uri, message.params.diagnostics);
                clearTimeout(settleTimer);
                if (diagnostics.size === files.length) settleTimer = setTimeout(() => finish(), DIAGNOSTICS_SETTLE_MS);
            } else if (message.method && message.id !== undefined) {
                const result =
                    message.method === "workspace/configuration" ? message.params.items.map(() => null) : null;
                send({ id: message.id, result });
            }
        }

        server.stdout.on("data", (chunk) => {
            buffer = Buffer.concat([buffer, chunk]);
            try {
                for (;;) {
                    const end = buffer.indexOf(HEADER_TERMINATOR);
                    if (end < 0) return;
                    const match = /content-length:\s*(\d+)/i.exec(buffer.subarray(0, end).toString());
                    if (!match) throw new Error("qmlls returned an invalid protocol header");
                    const length = Number(match[1]),
                        start = end + HEADER_TERMINATOR.length;
                    if (buffer.length < start + length) return;
                    const message = JSON.parse(buffer.subarray(start, start + length).toString());
                    buffer = buffer.subarray(start + length);
                    receive(message);
                }
            } catch (error) {
                finish(error);
            }
        });
        server.stderr.on("data", (chunk) => {
            stderr = (stderr + chunk.toString()).slice(-STDERR_BUFFER_LENGTH);
        });
        server.on("error", finish);
        server.on("exit", (code) => {
            if (!settled) finish(new Error(`qmlls exited before reporting all diagnostics (${code}).\n${stderr}`));
        });
        send({
            id: 1,
            method: "initialize",
            params: {
                processId: process.pid,
                rootUri: pathToFileURL(root).href,
                capabilities: {},
                workspaceFolders: [{ uri: pathToFileURL(root).href, name: path.basename(root) }]
            }
        });
    });
}

// Keep lint separate from the runtime suite so missing developer tooling can never masquerade as a passing lint run.
async function main() {
    console.log(`Provider contracts: ${checkProviders().join(", ")}; all implementations conform.`);
    console.log(`QML manifests: ${checkQmldir()} source types match their qmldir declarations.`);
    console.log(`Architecture: ${checkArchitecture().join("; ")}.`);
    const requirementAudit = auditCodeRequirements();
    const requirementFailures = reportRequirementFailures(requirementAudit);
    console.log(
        `Code requirements: ${requirementAudit.findings.length} findings, ${requirementAudit.recorded} recorded in the baseline, ${requirementFailures} new or stale.`
    );
    const qmlFiles = ["src", "tests"].flatMap((directory) => collect(path.join(root, directory), ".qml"));
    const jsFiles = ["src", "tests"].flatMap((directory) =>
        [".js", ".mjs"].flatMap((suffix) => collect(path.join(root, directory), suffix))
    );
    const shellFiles = ["src", "support", "tests"].flatMap((directory) => collect(path.join(root, directory), ".sh"));
    const jqFiles = collect(path.join(root, "src"), ".jq");
    const syntaxFailures = checkJavaScript(jsFiles);
    const shellFailures = checkShellAndJq(shellFiles, jqFiles);
    const diagnostics = await checkQml(findLanguageServer(), qmlFiles);
    console.log(
        `Lint: ${qmlFiles.length} QML files, ${jsFiles.length} JavaScript files, ${shellFiles.length} shell scripts, ${jqFiles.length} jq filters; ${diagnostics} QML warnings/errors, ${syntaxFailures} JavaScript syntax errors, ${shellFailures} shell or jq failures.`
    );
    if (diagnostics || syntaxFailures || shellFailures || requirementFailures) process.exitCode = 1;
}

module.exports = { collect, findLanguageServer };
if (require.main === module)
    main().catch((error) => {
        console.error(error.message);
        process.exitCode = 1;
    });
