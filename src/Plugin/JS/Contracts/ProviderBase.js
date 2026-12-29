// ProviderBase.js - abstract entry point that every git provider exports to the plugin.
// A provider entry extends this class and overrides every method; an inherited method throws a missing-method error.

.pragma library
.import "./PluginError.js" as PluginError

// Reject a provider whose entry point leaves a required method inherited.
function missing(method) {
    return PluginError.create("A git provider is misconfigured.", "Missing " + method, false);
}

var ProviderBase = class ProviderBase {
    // Return the stable identifier written into saved provider entries.
    typeId() {
        throw missing("typeId");
    }
    // Build the declared endpoints, limits and credential details for this provider.
    createProperties() {
        throw missing("createProperties");
    }
    // Build the provider API from its declaration and the runtime values its QML entry resolved.
    createApi(properties, runtime) {
        throw missing("createApi");
    }
};

// Expose the abstract entry point for provider implementations and contributor checks.
function create() {
    return new ProviderBase();
}
