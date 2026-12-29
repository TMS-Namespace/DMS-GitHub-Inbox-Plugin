// ProviderRegistry.test.js - verifies that the registry loads the GitHub entry into a validated facade and rejects a misconfigured entry.

"use strict";

const assert = require("node:assert/strict");
const { createRegistry, loadModule } = require("../../../../../Helpers/QmlJavaScript");
const registry = createRegistry();

const providerType = loadModule("src/Plugin/JS/Contracts/ProviderType.js", registry);
const providerApi = loadModule("src/Plugin/JS/Contracts/ProviderApi.js", registry);
const providerRegistry = loadModule("src/Plugin/JS/Helpers/Providers/ProviderRegistry.js", registry);
const gitHubEntry = loadModule("src/Providers/GitHub/JS/Integration/GitHubProvider.js", registry);

const runtime = {
    scripts: {
        fetchInbox: "/scripts/FetchInbox.sh",
        fetchAuthors: "/scripts/FetchAuthors.sh",
        extractAuthors: "/scripts/ExtractAuthors.sh",
        extractAuthorsFilter: "/scripts/ExtractAuthors.jq"
    }
};

// The registry loads the GitHub entry into a validated facade, and reports a misconfigured entry instead of returning a partial one.
const provider = providerRegistry.createProvider(gitHubEntry.create(), runtime);
assert.equal(provider.error, "");
assert.equal(provider.api.providerId, "github");
assert.equal(provider.api.providerId, provider.properties.providerId);
assert.equal(providerType.GitHub, "github");
assert.deepEqual(Array.from(providerApi.validate(provider.api, provider.properties)), []);
assert.equal(provider.properties.credentialKey, "github-token");
assert.equal(provider.properties.iconUrl, "https://github.com/favicon.ico");
assert.deepEqual(Array.from(provider.properties.requiredCommands), ["curl", "jq", "nice"]);

const misconfigured = providerRegistry.createProvider({}, runtime);
assert.equal(misconfigured.api, null);
assert.match(misconfigured.error, /misconfigured/);

console.log("Provider registry tests passed");
