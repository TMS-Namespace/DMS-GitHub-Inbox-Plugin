// CheckProviders.js - validates every provider entry point under src/Providers without starting QML.

"use strict";

const fs = require("node:fs");
const path = require("node:path");
const { createRegistry, loadModule } = require("../Helpers/QmlJavaScript");

const repositoryRoot = path.resolve(__dirname, "../..");
const providersDirectory = path.join(repositoryRoot, "src/Providers");

// Return the relative entry-point paths, one per provider folder, and fail if a provider lacks its entry point.
function discoverEntryPoints() {
    const entries = [];
    const providerNames = fs
        .readdirSync(providersDirectory, { withFileTypes: true })
        .filter((entry) => entry.isDirectory())
        .map((entry) => entry.name);
    for (const providerName of providerNames) {
        const entryPath = path.join(providersDirectory, providerName, "JS/Integration", `${providerName}Provider.js`);
        if (!fs.existsSync(entryPath))
            throw {
                name: "PluginError",
                userMessage: `Provider ${providerName} has no JavaScript entry point.`,
                details: `Expected ${path.relative(repositoryRoot, entryPath)}.`,
                retryable: false
            };
        const qmlEntryPath = path.join(
            providersDirectory,
            providerName,
            "QML/Integration",
            `${providerName}Provider.qml`
        );
        if (!fs.existsSync(qmlEntryPath))
            throw {
                name: "PluginError",
                userMessage: `Provider ${providerName} has no QML entry point.`,
                details: `Expected ${path.relative(repositoryRoot, qmlEntryPath)}.`,
                retryable: false
            };
        entries.push(path.relative(repositoryRoot, entryPath));
    }
    return entries;
}

// Load one copy of each QML JavaScript library and check every provider's declaration and API against the contracts.
function checkProviders() {
    const registry = createRegistry();
    const providerApi = loadModule("src/Plugin/JS/Contracts/ProviderApi.js", registry);
    const providerProperties = loadModule("src/Plugin/JS/Contracts/ProviderProperties.js", registry);
    const providerRegistry = loadModule("src/Plugin/JS/Helpers/Providers/ProviderRegistry.js", registry);
    const runtime = {
        scripts: {
            fetchInbox: "/audit/FetchInbox.sh",
            fetchAuthors: "/audit/FetchAuthors.sh",
            extractAuthors: "/audit/ExtractAuthors.sh",
            extractAuthorsFilter: "/audit/ExtractAuthors.jq"
        }
    };
    const providerIds = [];
    for (const entryPath of discoverEntryPoints()) {
        const entry = loadModule(entryPath, registry).create();
        const provider = providerRegistry.createProvider(entry, runtime);
        const errors = provider.api
            ? providerApi
                  .validate(provider.api, provider.properties)
                  .concat(providerProperties.validate(provider.properties))
            : [];
        if (provider.error || errors.length > 0) {
            const details = provider.error || errors.join(" ");
            throw {
                name: "PluginError",
                userMessage: `Provider at ${entryPath} failed validation.`,
                details,
                retryable: false
            };
        }
        providerIds.push(provider.api.providerId);
    }
    return providerIds;
}

module.exports = { checkProviders };

if (require.main === module) {
    try {
        process.stdout.write(`Provider contracts: ${checkProviders().join(", ")}; all implementations conform.\n`);
    } catch (error) {
        process.stderr.write(`${error.userMessage || "Provider validation failed."} ${error.details || ""}\n`);
        process.exitCode = 1;
    }
}
