# Provider guidance

Each git provider owns one folder here, `<Name>/`, with `JS/` and `QML/` implementations. Follow [Code Requirements](../../docs/code_requirements.md), section 6, for the integration boundary and the contracts.

- Entry points are `JS/Integration/<Name>Provider.js` and `QML/Integration/<Name>Provider.qml`. Nothing else in a provider folder is imported by the host.
- The declaration (`JS/<Name>ProviderProperties.js`) holds endpoints, limits, retry policy, credential storage and the commands the provider's requests run. Keep limits there, not in the host.
- The API (`JS/<Name>ProviderApi.js`) builds every request as `{command, stdin}`. Credentials go on stdin only, never in process arguments. Result readers turn process output into neutral values the host can display.
- Scripts that a request runs live in `QML/Integration/Scripts/`, beside the QML entry that resolves their local paths and passes them to the API.
- Provider-specific QML (the credential form) lives in `QML/Views/`. The host displays the provider's icon and credential form through `ProvidersManager`.
- Mirror the provider's structure in `tests/Unit/Providers/<Name>/JS/`. Run `node tests/Audits/CheckProviders.js` and `node tests/Audits/CheckArchitecture.js` after changing a provider.
