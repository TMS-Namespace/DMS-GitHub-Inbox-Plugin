// ProviderProperties.test.js - verifies that the declaration contract rejects unknown fields and out-of-range retry settings.

"use strict";

const assert = require("node:assert/strict");
const { createRegistry, loadModule } = require("../../../../Helpers/QmlJavaScript");
const registry = createRegistry();

const providerProperties = loadModule("src/Plugin/JS/Contracts/ProviderProperties.js", registry);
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
const provider = providerRegistry.createProvider(gitHubEntry.create(), runtime);

// The largest retry count the declaration accepts; the product checks this bound as a literal in ProviderProperties.js.
const MAXIMUM_REQUEST_RETRY_COUNT = 5;

// The declaration rejects unknown fields and out-of-range retry settings.
assert.match(
    providerProperties.validate({ ...provider.properties, unexpected: true }).join(" "),
    /Unknown provider property/
);
assert.match(
    providerProperties
        .validate({ ...provider.properties, requestRetryCount: MAXIMUM_REQUEST_RETRY_COUNT + 1 })
        .join(" "),
    /requestRetryCount/
);

console.log("Provider properties tests passed");
