// CheckCodeRequirements.js - static checks for the rules in docs/code_requirements.md that a script can decide.
// Rules: Each finding has a key made of file, rule and name, without line numbers, so the baseline survives code moving. A new
// finding fails, and so does a baseline entry that no longer occurs, so the recorded list can only shrink as violations are fixed.

"use strict";

const fs = require("node:fs");
const path = require("node:path");

const root = path.resolve(__dirname, "../..");
const defaultBaselinePath = path.join(__dirname, "CodeRequirementsBaseline.json");
const checkedRoots = ["src", "tests"];
const productRoot = "src";
const providerRoot = "src/Providers";
const hostStandInRoot = "tests/Helpers/HostModules/";
const checkedSuffixes = [".qml", ".js", ".mjs", ".jq", ".sh"];
const javaScriptSuffixes = [".js", ".mjs"];
const MAXIMUM_FILES_PER_FOLDER = 10;
const PARAMETER_LIMIT = 5;
const allowedSingleLetters = new Set(["i", "j"]);
const abbreviations = new Set([
    "c",
    "s",
    "k",
    "sel",
    "ctx",
    "fn",
    "btn",
    "tmp",
    "ts",
    "hrs",
    "seq",
    "isPR",
    "repo",
    "ids",
    "cb",
    "msg",
    "err",
    "res",
    "req",
    "cfg",
    "idx",
    "val",
    "obj",
    "arr",
    "el",
    "evt",
    "ev",
    "str",
    "num",
    "buf",
    "pr",
    "tk",
    "dt",
    "cnt",
    "pos"
]);
const emDash = String.fromCharCode(0x2014);
const reportingPattern =
    /\bthrow\b|sendMessage|[Rr]eport|fromException|PluginLogger|Logger\.|errorContract|\.error\(|\.warn\(/;
// A catch whose body states "documented exception:" is a deliberate, explained exception to the rule against swallowing errors.
const documentedExceptionPattern = /documented exception:/;
const functionNamePattern = /\bfunction\s+([A-Za-z_$][\w$]*)\s*\(/g;
const declaredFunctionPattern =
    /^\s*(?:(?:readonly|default|required|export|async|static)\s+)*function\s+([A-Za-z_$][\w$]*)\s*\(/;
const parameterPattern = /(?:\bfunction\s+([A-Za-z_$][\w$]*)|(?:const|let|var)\s+([A-Za-z_$][\w$]*)\s*=)\s*\(([^)]*)\)/;

// Patterns that product code may not use in any file type, each recorded under its rule name.
const productPatterns = [
    { rule: "console", pattern: /\bconsole\./, message: "calls console directly; use the logging service." },
    {
        rule: "raw-timer",
        pattern: /\bsetTimeout\s*\(|\bsetInterval\s*\(/,
        message: "uses a raw timer; use an explicit Timer."
    },
    {
        rule: "global-memory",
        pattern: /\b(?:getGlobalVar|setGlobalVar)\b/,
        message: "uses Dux global memory; use a shared singleton service."
    },
    { rule: "dank-wrapper", pattern: /\bDank[A-Z]/, message: "uses a deprecated Dank wrapper." }
];

// Patterns that product JavaScript modules may not use, because they are pure logic without logging or bare errors.
const javaScriptPatterns = [
    {
        rule: "bare-error",
        pattern: /\bthrow new Error\(|\bthrow\s+["'`]/,
        message: "throws a bare Error or string; throw PluginError instead."
    },
    {
        rule: "logging-in-javascript",
        pattern: /\bLogger\b|\bPluginLogger\b|\.debug\(|\.error\(/,
        message: "logs from a JavaScript module; keep logging in QML."
    }
];

// Build one finding whose key ignores line numbers, so a baseline entry stays valid when code moves.
function makeFinding(relative, rule, name, message) {
    return { key: [relative, rule, name].join("|"), message: `${relative}: ${message}` };
}

// Report whether a name abbreviates its meaning; single letters are allowed only for running indexes.
function isAbbreviation(name) {
    return (name.length === 1 && !allowedSingleLetters.has(name)) || abbreviations.has(name);
}

// Collect every file with a checked suffix below one directory, skipping generated editor imports and dependencies.
function collectFiles(directory, files) {
    if (!fs.existsSync(directory)) return;
    for (const entry of fs.readdirSync(directory, { withFileTypes: true })) {
        const full = path.join(directory, entry.name);
        if (entry.isDirectory()) {
            if (entry.name !== "lint-imports" && entry.name !== "node_modules") collectFiles(full, files);
        } else if (checkedSuffixes.some((suffix) => entry.name.endsWith(suffix))) files.push(full);
    }
}

// Collect every directory below one folder, skipping generated editor imports and dependencies.
function collectDirectories(directory, directories) {
    directories.push(directory);
    for (const entry of fs.readdirSync(directory, { withFileTypes: true })) {
        if (!entry.isDirectory() || entry.name === "lint-imports" || entry.name === "node_modules") continue;
        collectDirectories(path.join(directory, entry.name), directories);
    }
}

// Report the rules that apply to every checked file: a header comment and no em dash.
function fileWideFindings(relative, text) {
    const findings = [];
    const lines = text.split("\n");
    const body = lines[0].startsWith("#!") ? lines.slice(1) : lines;
    const firstLine = body.find((line) => line.trim() !== "") || "";
    if (!/^\s*(\/\/|#)/.test(firstLine))
        findings.push(makeFinding(relative, "header", "first-line", "starts without a header comment."));
    if (text.includes(emDash)) findings.push(makeFinding(relative, "em-dash", "character", "contains an em dash."));
    return findings;
}

// Report each forbidden pattern in product code once per file; JavaScript modules get the extra logging and error rules.
function productFindings(relative, text, isJavaScript) {
    const patterns = isJavaScript ? productPatterns.concat(javaScriptPatterns) : productPatterns;
    return patterns
        .filter((entry) => entry.pattern.test(text))
        .map((entry) => makeFinding(relative, entry.rule, entry.rule, entry.message));
}

// Matches a colon after a string literal, which marks the literal as an object key.
const keyPattern = /\s*:/y;
// Split source text into its code, with comments and string contents blanked, and the string literals it held.
// Each literal records its value and whether it is an object key, so key names are not counted as hard-coded text.
function splitLiterals(text) {
    let code = "";
    const literals = [];
    let index = 0;
    while (index < text.length) {
        const character = text[index];
        const following = text[index + 1];
        if (character === "/" && following === "/") {
            while (index < text.length && text[index] !== "\n") {
                code += " ";
                index++;
            }
        } else if (character === "/" && following === "*") {
            const end = text.indexOf("*/", index + 2);
            const stop = end === -1 ? text.length : end + 2;
            for (; index < stop; index++) code += text[index] === "\n" ? "\n" : " ";
        } else if (character === '"' || character === "'" || character === "`") {
            const start = index;
            let value = "";
            index++;
            while (index < text.length && text[index] !== character && (character === "`" || text[index] !== "\n")) {
                if (text[index] === "\\" && index + 1 < text.length) value += text[index++];
                value += text[index++];
            }
            index++;
            const before = code.trimEnd().slice(-1);
            keyPattern.lastIndex = index;
            const isKey = (before === "" || "{,".includes(before)) && keyPattern.test(text);
            literals.push({ value, isKey, start });
            code += character + " ".repeat(value.length) + character;
        } else {
            code += character;
            index++;
        }
    }
    return { code, literals };
}

// Values that are allowed in code without a constant: zero, one and two are counts, offsets and halves.
const allowedNumberValues = new Set(["0", "1", "2"]);
const numberPattern = /(?<![\w$.])\d+(?:\.\d+)?(?![\w$])/g;
// A declared default whose whole value is a number names that value, so it is allowed. A top-level upper-case constant is
// allowed too, declared with var in files that Qt.include loads into a worker, where const values collide.
const declaredNumberPattern =
    /^\s*(?:readonly\s+)?property\s+[\w.<>[\]]+\s+[A-Za-z_$][\w$]*\s*:\s*-?\d+(?:\.\d+)?\s*;?\s*$|^(?:const|var)\s+[A-Z][A-Z\d_]*\s*=\s*-?\d+(?:\.\d+)?\s*;?\s*$/;
// Declaration modules hold the limits their owner declares, so they may contain numbers.
const declarationFilePattern = /(?:Properties|Constants)\.(?:js|qml)$/;
const localTimePattern =
    /\b(getHours|getMinutes|getSeconds|getDate|getDay|getMonth|getFullYear|getTimezoneOffset|toLocale\w*|toTimeString|toDateString)\s*\(|\bQt\.formatDate(?:Time)?\(|\bQt\.formatTime\(/g;
const MINIMUM_REPEATED_LENGTH = 3;
// JavaScript type names used in typeof checks are language words, not hard-coded values.
const languageTypeNames = new Set(["object", "string", "function", "number", "boolean", "undefined", "symbol"]);

// A domain value is a lower-case identifier such as thread_done; text with spaces, capitals or punctuation is UI or log text.
const domainValuePattern = /^[a-z][a-z\d]*(?:_[a-z\d]+)*$/;
// Log calls take free text, which is not a domain value, so their lines are not counted.
const loggingLinePattern = /PluginLogger\.|\.debug\(|\.error\(|\.warn\(/;

// Report whether a string literal is a domain value that a repeated count should consider.
function isRepeatableDomainValue(literal, text) {
    if (literal.isKey || literal.value.length < MINIMUM_REPEATED_LENGTH || languageTypeNames.has(literal.value))
        return false;
    if (!domainValuePattern.test(literal.value)) return false;
    const lineStart = text.lastIndexOf("\n", literal.start) + 1;
    const lineEnd = text.indexOf("\n", literal.start);
    const line = text.slice(lineStart, lineEnd === -1 ? text.length : lineEnd);
    return !loggingLinePattern.test(line);
}

// Report each number other than 0, 1 and 2 in test code: a test declares it as a named constant, or uses the product constant it equals.
function testNumberFindings(relative, text) {
    const { code } = splitLiterals(text);
    const numbers = new Set();
    for (const line of code.split("\n")) {
        if (declaredNumberPattern.test(line)) continue;
        for (const match of line.matchAll(numberPattern)) {
            if (!allowedNumberValues.has(String(Number(match[0])))) numbers.add(match[0]);
        }
    }
    return [...numbers]
        .sort()
        .map((value) =>
            makeFinding(
                relative,
                "test-hard-coded-number",
                value,
                `uses the number ${value} in test code; declare a named constant, or use the product constant it equals.`
            )
        );
}

// Report hard-coded numbers, repeated domain values, URLs and local-time calls in product code.
function literalFindings(relative, text) {
    const findings = [];
    const { code, literals } = splitLiterals(text);
    if (!declarationFilePattern.test(relative)) {
        const numbers = new Set();
        for (const line of code.split("\n")) {
            if (declaredNumberPattern.test(line)) continue;
            for (const match of line.matchAll(numberPattern)) {
                if (!allowedNumberValues.has(String(Number(match[0])))) numbers.add(match[0]);
            }
        }
        for (const value of [...numbers].sort())
            findings.push(
                makeFinding(
                    relative,
                    "hard-coded-number",
                    value,
                    `uses the number ${value} in code; declare a constant.`
                )
            );
    }
    const counts = new Map();
    for (const literal of literals) {
        if (!isRepeatableDomainValue(literal, text)) continue;
        counts.set(literal.value, (counts.get(literal.value) || 0) + 1);
    }
    for (const [value, count] of [...counts].sort(([left], [right]) => (left < right ? -1 : 1))) {
        if (count > 1)
            findings.push(
                makeFinding(relative, "repeated-string", value, `repeats the text "${value}"; declare a constant.`)
            );
    }
    // Providers own their endpoints, and declaration or constants modules hold the values their owner declares.
    if (!relative.startsWith(providerRoot + "/") && !declarationFilePattern.test(relative)) {
        for (const literal of literals) {
            if (literal.value.includes("://"))
                findings.push(
                    makeFinding(relative, "hard-coded-url", literal.value, `hard-codes the URL "${literal.value}".`)
                );
        }
    }
    // Views show times to the user, so local time is allowed there; logic elsewhere must use UTC.
    const localNames = new Set(
        relative.includes("/Views/")
            ? []
            : [...code.matchAll(localTimePattern)].map((match) => (match[1] || match[0]).replace(/\s*\($/, ""))
    );
    for (const name of [...localNames].sort())
        findings.push(makeFinding(relative, "local-time", name, `uses local time through ${name}; use UTC.`));
    return findings;
}

// Report each product function declared without a comment on the line above it.
function undocumentedFindings(relative, lines) {
    const findings = [];
    lines.forEach((line, index) => {
        const declaration = declaredFunctionPattern.exec(line);
        if (!declaration) return;
        let previous = index - 1;
        while (previous >= 0 && lines[previous].trim() === "") previous--;
        const documented = previous >= 0 && /^\s*(\/\/|\/\*|\*)/.test(lines[previous]);
        if (!documented)
            findings.push(
                makeFinding(
                    relative,
                    "undocumented-function",
                    declaration[1],
                    "declares a function without a comment above it."
                )
            );
    });
    return findings;
}

// Report each function or constant function whose parameter list reaches the limit, so a contract should carry the data.
function parameterFindings(relative, lines) {
    const findings = [];
    for (const line of lines) {
        const declaration = parameterPattern.exec(line);
        if (!declaration) continue;
        const [, declaredName, arrowName, parameterList] = declaration;
        const name = declaredName || arrowName;
        const count = parameterList.split(",").filter((parameter) => parameter.trim() !== "").length;
        if (count >= PARAMETER_LIMIT)
            findings.push(
                makeFinding(relative, "parameter-count", name, `takes ${count} parameters; group them in a contract.`)
            );
    }
    return findings;
}

// Report each declared name that abbreviates its meaning, including lambda parameters and QML properties.
function abbreviationFindings(relative, text) {
    const names = new Set();
    for (const match of text.matchAll(/\b(?:let|const|var)\s+([A-Za-z_$][\w$]*)/g)) names.add(match[1]);
    for (const match of text.matchAll(/\(\s*([A-Za-z_$][\w$]*)\s*\)\s*=>/g)) names.add(match[1]);
    for (const match of text.matchAll(/(?<![\w$.])([A-Za-z_$][\w$]*)\s*=>/g)) names.add(match[1]);
    for (const match of text.matchAll(/\bproperty\s+[\w.<>[\]]+\s+([A-Za-z_$][\w$]*)/g)) names.add(match[1]);
    return [...names]
        .filter(isAbbreviation)
        .sort()
        .map((name) => makeFinding(relative, "abbreviation", name, `declares the abbreviated name "${name}".`));
}

// Return the index of the brace that closes a block whose body starts at the given index.
function closingBraceIndex(text, start) {
    let depth = 1;
    for (let index = start; index < text.length; index++) {
        if (text[index] === "{") depth++;
        else if (text[index] === "}" && --depth === 0) return index;
    }
    return text.length;
}

// Report each catch block that neither rethrows nor reports its error, naming the function that contains it.
function swallowedFindings(relative, text) {
    const findings = [];
    const occurrences = new Map();
    for (const match of text.matchAll(/\bcatch\s*\([^)]*\)\s*\{/g)) {
        const bodyStart = match.index + match[0].length;
        const body = text.slice(bodyStart, closingBraceIndex(text, bodyStart));
        if (reportingPattern.test(body) || documentedExceptionPattern.test(body)) continue;
        const enclosing = [...text.slice(0, match.index).matchAll(functionNamePattern)].pop();
        const name = enclosing ? enclosing[1] : "module";
        const occurrence = (occurrences.get(name) || 0) + 1;
        occurrences.set(name, occurrence);
        const detail = occurrence > 1 ? `${name}#${occurrence}` : name;
        findings.push(
            makeFinding(
                relative,
                "swallowed-exception",
                detail,
                `catches an error in ${name} without rethrowing or reporting it.`
            )
        );
    }
    return findings;
}

// Report a QML view that imports Qt Controls, because views use the shared Dux widgets instead.
function viewFindings(relative, text) {
    return /^\s*import\s+QtQuick\.Controls\b/m.test(text)
        ? [
              makeFinding(
                  relative,
                  "qt-controls-in-view",
                  "QtQuick.Controls",
                  "imports Qt Controls; use the shared Dux widgets."
              )
          ]
        : [];
}

// Report a QML file that declares more than one top-level type, since each file holds exactly one type.
function typeFindings(relative, text) {
    const topLevelTypes = text.match(/^[A-Z][A-Za-z\d_.]*\s*\{/gm) || [];
    return topLevelTypes.length > 1
        ? [makeFinding(relative, "multiple-types", "top-level", `declares ${topLevelTypes.length} top-level types.`)]
        : [];
}

// Report each product folder that holds more files than the grouping limit allows.
function folderFindings(projectRoot) {
    const directories = [];
    if (fs.existsSync(path.join(projectRoot, productRoot)))
        collectDirectories(path.join(projectRoot, productRoot), directories);
    return directories.flatMap((directory) => {
        const files = fs.readdirSync(directory, { withFileTypes: true }).filter((entry) => entry.isFile()).length;
        if (files <= MAXIMUM_FILES_PER_FOLDER) return [];
        const relative = path.relative(projectRoot, directory).split(path.sep).join("/");
        return [makeFinding(relative, "folder-size", "files", `holds ${files} files; group them into subfolders.`)];
    });
}

// Run every check over each checked file and each product folder, keeping the first finding for each key.
function collectFindings(projectRoot) {
    const byKey = new Map();
    const addAll = (findings) => {
        for (const finding of findings) if (!byKey.has(finding.key)) byKey.set(finding.key, finding);
    };
    const files = [];
    for (const checkedRoot of checkedRoots) collectFiles(path.join(projectRoot, checkedRoot), files);
    for (const file of files.sort()) {
        const relative = path.relative(projectRoot, file).split(path.sep).join("/");
        const text = fs.readFileSync(file, "utf8");
        const lines = text.split("\n");
        const isProduct = relative.startsWith(productRoot + "/");
        const isJavaScript = javaScriptSuffixes.some((suffix) => file.endsWith(suffix));
        const isQml = file.endsWith(".qml");
        addAll(fileWideFindings(relative, text));
        addAll(abbreviationFindings(relative, text));
        addAll(parameterFindings(relative, lines));
        if (isProduct) {
            addAll(productFindings(relative, text, isJavaScript));
            addAll(undocumentedFindings(relative, lines));
            if (isJavaScript) addAll(swallowedFindings(relative, text));
            if (isJavaScript || isQml) addAll(literalFindings(relative, text));
        } else if ((isJavaScript || isQml) && !relative.startsWith(hostStandInRoot)) {
            // Host stand-ins copy the installed host's own literal values, so they are exempt from the test-number rule.
            addAll(testNumberFindings(relative, text));
        }
        if (isProduct && isQml && relative.includes("/Views/")) addAll(viewFindings(relative, text));
        if (isProduct && isQml) addAll(typeFindings(relative, text));
    }
    addAll(folderFindings(projectRoot));
    return [...byKey.values()];
}

// Read the recorded findings; a missing baseline means nothing is recorded yet.
function readBaseline(baselinePath) {
    if (!fs.existsSync(baselinePath)) return new Set();
    const entries = JSON.parse(fs.readFileSync(baselinePath, "utf8"));
    if (!Array.isArray(entries) || entries.some((entry) => typeof entry !== "string"))
        throw new Error(`${baselinePath} must hold a JSON array of strings.`);
    return new Set(entries);
}

// Compare the current findings with the recorded baseline; new findings and stale entries both count as failures.
function auditCodeRequirements(options = {}) {
    const projectRoot = options.root || root;
    const baseline = readBaseline(options.baselinePath || defaultBaselinePath);
    const findings = collectFindings(projectRoot);
    const currentKeys = new Set(findings.map((finding) => finding.key));
    return {
        findings,
        recorded: findings.filter((finding) => baseline.has(finding.key)).length,
        newFindings: findings.filter((finding) => !baseline.has(finding.key)),
        staleEntries: [...baseline].filter((key) => !currentKeys.has(key)).sort()
    };
}

// Print each new finding and each stale baseline entry, and return how many failures there are.
function reportRequirementFailures(audit) {
    for (const finding of audit.newFindings) console.error(finding.message);
    for (const key of audit.staleEntries)
        console.error(`Baseline entry no longer occurs; remove it from CodeRequirementsBaseline.json: ${key}`);
    return audit.newFindings.length + audit.staleEntries.length;
}

module.exports = { auditCodeRequirements, reportRequirementFailures };

if (require.main === module) {
    const audit = auditCodeRequirements();
    const failures = reportRequirementFailures(audit);
    console.log(
        `Code requirements: ${audit.findings.length} findings, ${audit.recorded} recorded in the baseline, ${failures} new or stale.`
    );
    if (failures) process.exitCode = 1;
}
