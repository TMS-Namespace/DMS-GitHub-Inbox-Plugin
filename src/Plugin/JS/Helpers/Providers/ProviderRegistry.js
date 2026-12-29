// ProviderRegistry.js - validates a provider entry point and creates its validated API facade.

.pragma library
.import "../../Contracts/ProviderApi.js" as ProviderApi
.import "../../Contracts/ProviderProperties.js" as ProviderProperties

// Create one provider's facade, or report why it cannot load; a partial API is never returned.
function createProvider(entry, runtime) {
    if (!entry || typeof entry.createProperties !== "function" || typeof entry.createApi !== "function")
        return { api: null, properties: null, error: "The provider entry point is misconfigured." };

    var properties = entry.createProperties();
    var propertyErrors = ProviderProperties.validate(properties);
    if (propertyErrors.length > 0) return { api: null, properties: properties, error: propertyErrors.join(" ") };

    var api = entry.createApi(properties, runtime || {});
    var apiErrors = ProviderApi.validate(api, properties);
    if (apiErrors.length > 0) return { api: null, properties: properties, error: apiErrors.join(" ") };

    return { api: api, properties: properties, error: "" };
}
