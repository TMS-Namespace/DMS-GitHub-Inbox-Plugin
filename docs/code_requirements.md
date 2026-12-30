# Code requirements

Generic rules for QML and JavaScript plugins in this style. They describe how code is divided, named, tested and
failed, not what any one plugin does.

## 0. Naming and style

- Always add comments to all classes, entities, functions, and complex logic.
- Use easily readable language for comments and documents, do not be very abstract.
- Always prefer to use `OOP`-like programming, and following `SOLID` principles and clean code.
- Do not use the em dash character.
- Use clear, descriptive names. No abbreviations (`c`, `s`, `k`, `sel`, `ctx`, `fn`, `btn`, `tmp`), including in
  lambdas, loops over keys, shell variables and QML ids. `i` (and `j` when nested) is fine for a running index.
- Name a variable for what it **is**: `selection`, `pluginService`, `pendingGroup`, not its type or a shortening.
- Do not shadow or reuse a name for a different meaning in the same scope.
- Every file starts with a short header stating its role and its rules.
- Match the surrounding code: comment density, naming, idiom.
- Comments must describe the actual function or constraint. Do not paste generic contract text onto
  unrelated functions or claim validation, bounds, retries or state changes the implementation does not perform.
  Review generated code and comments before submission; the disclosure does not replace that review.
- Keep each JavaScript module line count small; split it by responsibility before it grows further.
- One concept, one place: no duplicated approaches (for example, one clamp function, not two variants).
- Prefer using contracts that are defined in dedicated separate files, instead of passing many parameters around (five or more),
  or building structures in place.
- Avoid hard coding numbers and strings; declare them as constants instead. A number other than 0, 1 or 2 is always a
  constant. A constant used only in its own file or entity is declared at the top of that file. A constant that more than
  one file uses is declared in a dedicated constants module, placed as described in _Constants placement_ below.
- A **domain value** (a state, kind, mode or category, such as `thread_done` or `older`) is an enum, not a constant. Put it
  in a value-domain enum in the `Contracts` folder. If something can be an enum, prefer the enum over constants.
- Log and UI text may use a constant when that keeps the text in one place and helps to reuse it. It is not required:
  a message written once, where it is shown or logged, may stay as it is.
- **Shared files.** A file that several consumers use sits in the folder of its highest-level consumer, or one level above
  that folder. Take the top-level folder of each consumer under its layer (in QML `Views`, `Services` and `Helpers`; in JS
  `Helpers` and `Storage`). The highest is the one nearest the layer root. When several are equally high, the file may sit in
  any of them.
- **Constants placement.** The plugin's shared constants are one module each, placed by the shared-files rule:
  `src/Plugin/QML/Helpers/PluginConstants.qml` (the `PluginConstants` singleton, used from `Views`, `Services` and `Helpers`) and
  `src/Plugin/JS/Helpers/PluginJsConstants.js` (used from `Helpers` and `Storage`). A constant used only by one provider stays
  in that provider's folder (`GitHubConstants.js`).
- **Constants module layout.** A constants module groups its values under section headings. Each heading sits directly above
  the values of its own group, never in one block at the top of the file.
- Tests use the same constants as the code they check, instead of repeating literal values, so a changed limit changes
  the test too. A literal is kept in a test only when the literal is the behaviour under test.

## 1. Division of labour (QML vs JavaScript)

- **QML defines what exists, how things are connected, and how they react to change.** UI, observable state,
  property bindings, singletons shared across widgets, service objects, and system objects (such as `Process`).
- **JavaScript decides and calculates.** Parsing, formatting, validation, policies, migrations, request building.
  Reusable logic lives in `.js` modules; short component-specific handlers may stay inside QML.
- Prefer QML. Add JavaScript only when a calculation or decision needs it, and keep the total small.
- JavaScript modules never touch UI, QML types or logging; they take plain data and return plain data.
  The one exception is a worker entry point (a `*BackgroundWorker.js` file), which must use the `WorkerScript` global
  to receive and send messages. It only wires the pure modules it includes and holds no decisions of its own.
- JavaScript modules should preferably be stateless. Use `.pragma library`; classes and per-instance data are allowed.
  Shared queues, timers, caches, and observable application state belong to QML objects.
- Avoid mixing languages: A QML file shall contain pure QML, similarly for JS. However, this covers other languages, like Bash etc.. that should be in separate dedicated files.

## 2. Layers and folders

- The plugin lives in `src/Plugin/` (`JS/` and `QML/`); providers live in `src/Providers/`. Tests live in `tests/` and mirror
  the source: `tests/Unit/Plugin/JS/` mirrors `src/Plugin/JS/`, `tests/Integration/Plugin/QML/` mirrors `src/Plugin/QML/`, and
  `tests/Unit/Providers/<Name>/JS/` mirrors `src/Providers/<Name>/JS/`. When a source folder moves or merges, its test folder
  moves the same way. Each folder has one role:
    - `src/Plugin/QML/Contracts`: data holders.
    - `src/Plugin/QML/Services`: stateful objects shared across the plugin, grouped by role into `InboxServices`,
      `AuthorServices`, `CacheServices` and `HostServices` (provider manager, secrets, settings, notifications, errors and API statistics).
    - `src/Plugin/QML/Views`: UI only, grouped by the surface it belongs to: `SettingsViews`, `PopUpViews`, `InboxListViews`
      and `BarViews`; `SharedViews` holds controls that several surfaces use.
    - `src/Plugin/QML/BackgroundWorkers`: bounded background process and parsing workers.
    - `src/Plugin/QML/Helpers`: the plugin's QML helpers. Per-widget controllers, such as `WidgetController`, wire one widget's
      services for `Widget.qml`; they receive data and emit signals, and never reference visual items. Also here: per-widget
      calculations, grouping models and presentation helpers, and the shared `PluginConstants` singleton. Do not put shared
      queues, caches, or storage here.
    - `src/Plugin/QML/Services/Scripts`: shell scripts that the cache and host services start, kept out of the QML files.
    - `src/Plugin/JS/Contracts`: value domains (enums with `isValid`/`label`) and the exception type.
    - `src/Plugin/JS/Helpers`: pure logic modules, grouped by function: `Cache` (cache commands, cache state and local paths),
      `Inbox` (grouping, group loading, inbox operations and inbox rules), `Display` (calendar time and message row rules) and
      `Providers` (the provider registry). The shared `PluginJsConstants` module sits at the top of the folder.
    - `src/Plugin/JS/Storage`: cache-format decoding, migration and serialization before data enters runtime state.
    - `src/Providers/<Name>/`: everything specific to one git provider, in its `JS/` and `QML/` folders (see section 6).
      Shell and jq scripts that its requests run live in `QML/Integration/Scripts/`, beside the provider's QML entry point.
- Stateful cache, secret-storage, API-statistics, request, and resource-queue components belong in `src/Plugin/QML/Services`, even when used by one view.
- Dependencies point one way: Views → Helpers/Services → Contracts. A lower layer never imports a higher one.
- Keep DMS entry points focused on composing views and connecting host APIs. Per-instance controller helpers own
  form actions and widget lifecycles. Controllers receive data and emit signals; they never reference visual controls.
- Shared Dux widgets use `qs.DCommon.Widgets` and their current `D*` names. Keep shell-specific plugin types in
  `qs.Modules.Plugins`. Bar text and icons follow the host's `textSize` and `iconSize`.
- Use shared `DActionButton`, `DButton`, `DButtonGroup`, `DFlickable` and `DScrollbar` instead of rebuilding
  their behavior from Qt controls. Use `DTooltipHost` with `multiline: true` for error tooltips. Layout items,
  message surfaces and hyperlink hit areas may use Qt primitives. Do not use deprecated Dank* wrappers.
- One type per file; the file name equals the type name. Every QML folder has a `qmldir` listing exactly its files.
- Group a folder into subfolders by role once it grows past about ten files. The plugin's root `qmldir` lists every type
  with its subfolder path, so a file imports the plugin root (`import "../.."`) rather than individual subfolders.

## 3. Contracts (shared data structures)

- A contract is a QML type with typed properties. It is a **data holder**.
- Allowed in a contract: defaults, and a validity flag **per single field**. Not allowed: parsing, loops,
  cross-field checks, policy, conversion, I/O.
- Cross-field validation, parsing, clamping and conversion go to separate JS modules or services.
- One contract per file. When a new shared structure appears, add its contract, a test, and an audit entry.
- Where building thousands of objects would cost more than it gives (raw bulk data), keep plain data and wrap
  only what is stored or shown. Bulk data is bounded by what is needed (section 8).
- Enumerations of "what exists" are one enum (for example a `ProviderType`); nothing else enumerates it.

## 4. Services

- A service is **stateful**: it owns state (queues, caches, configuration, lists of loaded things).
  Stateless helpers are not services; they are JS modules.
- Shared state is a `pragma Singleton` registered in `qmldir` as `singleton`. Per-resource state (one queue per
  external provider) is an instance created and handed out by a singleton manager.
- A manager only manages: it enumerates what is supported, initialises it, and hands out the facade. It does no
  work itself.
- A facade is the **only** door to its resource. The rest of the code never reaches around it to the underlying
  JavaScript API. Enforce this with an audit test.
- The facade rule applies inside an integration. The boundary between the host code and each integration is in section 6.
- A broken component is recorded and reported (a load error list); it never prevents the others from working.
- Dux global memory (`getGlobalVar` / `setGlobalVar`) is not used for shared state or for signals between surfaces. Use a
  shared singleton service instead. Global memory is allowed only with a rigid justification written next to the call.

## 5. Data formats and migration

- Only the current data format flows through the code. Handling of older saved formats lives in **one** module in the
  storage layer and runs before anything else sees the data.
- Persisted data is never silently discarded: damaged data is reported and backed up before anything can overwrite it.
- Every write reports whether it really happened; a failed write is shown to the user and never looks like success.
- Only one object touches storage; everything else goes through it.
- Persisted identifiers are stable internal handles (UUIDs), never display text.

## 6. Providers (external git services)

- Each provider is one folder, `src/Providers/<Name>/`, with a `JS/` and a `QML/` folder. Everything specific to that
  service lives there: endpoints, declared limits, request building, response reading, scripts, parser worker, credential
  form and icon.
- Entry points are the only public files: `JS/Integration/<Name>Provider.js` and `QML/Integration/<Name>Provider.qml`.
  The other files of a provider are private to it.
- **Integration boundary.** The host imports a provider only through `src/Plugin/QML/Services/HostServices/ProvidersManager.qml`, which
  imports both entry points and is the only host file that names a provider. A provider imports only its own folder and
  the shared contracts and helpers in `src/Plugin/JS/Contracts` and `src/Plugin/JS/Helpers`. It never imports host views, services,
  workers or tools. `node tests/Audits/CheckArchitecture.js` enforces both rules and runs in lint.
- **Provider-neutral host.** The host builds no provider request. It runs the `{command, stdin}` a provider returns,
  writes the stdin, and reads results through the provider API. It never names a provider's endpoints, headers, scripts,
  protocol markers or credential format. The plugin's own identity (its name, plugin id, storage app id and notification
  name) is the only provider vocabulary the host keeps.
- **Entry point contract.** The JavaScript entry extends `src/Plugin/JS/Contracts/ProviderBase.js` and overrides `typeId`,
  `createProperties` and `createApi`; an inherited method throws a missing-method error. The QML entry extends
  `src/Plugin/QML/Contracts/ProviderBase.qml` and supplies `iconSource`, `credentialSettingsType`, `scriptPaths` and
  `parserWorkerSource`.
- **Declaration contract.** `src/Plugin/JS/Contracts/ProviderProperties.js` lists every key a declaration has. Unknown or missing
  keys, invalid types and inconsistent limits are errors, checked as a whole when the provider loads.
- **API contract.** `src/Plugin/JS/Contracts/ProviderApi.js` lists every method a provider API must implement. Request builders
  return `{command, stdin}`, and result readers take the process output. A provider whose API lacks a method does not load.
- **Registry.** `src/Plugin/JS/Helpers/Providers/ProviderRegistry.js` validates an entry and returns `{api, properties, error}`; a partial
  API is never returned. `ProvidersManager.qml` lists the providers the plugin loads.
- Providers stay stateless. They know nothing about storage, UI, timers or other providers. Retry policy and timing are
  declared and built by the provider, not repeated by request callers.
- Limits (ranges, page sizes, polling rates) are declared by the provider and verified against the real service.
  Requests outside the declared limits are refused before any request is made.
- Persisted field names are a storage format decision, not a provider decision. Renaming one needs a migration in
  `src/Plugin/JS/Storage`.
- Add a provider with one folder, one `ProviderType` value, one `ProvidersManager.qml` entry and its tests under
  `tests/Unit/Providers/<Name>/JS/` and `tests/Integration/Providers/<Name>/QML/`. Then run `node tests/Audits/CheckProviders.js`
  and `node tests/Audits/CheckArchitecture.js`.

## 7. Error handling

- JavaScript throws one typed error (`PluginError`) with a friendly `userMessage`, developer `details`, and a
  `retryable` flag. Never throw a bare `Error` or a string.
- Only QML layers catch and report, through one error service. Users only ever see `userMessage`; raw exception
  text goes to the log.
- Nothing swallows an exception. A `catch` rethrows, reports, wraps, or is a documented exception. A documented exception
  says so in its body with the words `documented exception:` followed by the reason; the audit accepts only those.
- Logging goes through one logging service (a singleton) that alone knows dev mode: callers just call
  `debug(scope, text)` / `error(scope, text)` and never check dev mode or use `console.*`. Log decisions and outcomes (queued, started, retried, finished with counts, saved, migrated, skipped
  and why), never URLs, keys or credentials.
- Retry only transient failures, a bounded number of times, with growing delay; permanent failures are final.
  Every loop and queue is bounded.
- A failure shown per item (a card, a row) replaces only the information that failed; the item stays usable.
- Notifications are rate-limited so a failing source cannot spam the user.

## 8. Efficiency and limits

- Work is bounded by what is needed: compute the window (for example, a count of newest items) up front, request no
  more than the API allows, and parse only that many.
- Timers are explicit and one-shot unless there is a reason to repeat; repeating timers stop when there is nothing
  to do. No raw `setTimeout`/`setInterval`.
- Process work (shell, network) is queued and limited in concurrency.
- Share identical in-flight requests while preserving each caller's context, parsing limits and error handling.
  Discard obsolete callers before launching queued work.
- Restore the refresh schedule only for valid cached data with matching settings and sane timestamps.
  Startup fetches only what is due; an explicit manual refresh still fetches immediately, subject to rate limits.

## 9. Time, text and security

- All stored, compared and calculated times are UTC. Local time is used only where a view shows a time to the user
  (relative labels, and absolute labels such as "Updated HH:MM"); never in logic, storage or comparisons.
- Values reaching a shell or URL are validated by a strict anchored pattern that cannot admit whitespace, quotes or
  shell/URL metacharacters. Pass URLs and arguments as separate process arguments; never splice them into shell text.
- Secrets are not logged, and not stored as plain text where an alternative exists.
- No hard-coded user-visible defaults scattered in code: defaults and limits live in constants or in the declaration that owns them.

## 10. Testing

- Test on the real runtime where behaviour depends on it. Run QML headless and instantiate real contracts, services
  and singletons; text-matching a source file is not a behaviour test.
- Layers of tests:
    - Node tests for pure logic.
    - Real QML tests for contracts, services and facades.
    - Static audits for architecture rules (layers, one contract per file, no legacy handling outside the migration
      module, JS size ceiling, no direct reach around a facade).
    - An opt-in live test that exercises the real external services end to end.
- Load the real entry points (the widget, the settings page) in an integration test, against stand-ins for the host's
  own modules that keep the host's contract (required properties, types, when data is delivered), with the network and
  other external tools replaced by deterministic fakes. A unit test of each file cannot see ordering and timing
  problems between them.
- Stand-ins for the host's modules must sit exactly where the real types live (audited against the installed host
  when present); a stand-in in the wrong module hides a missing import.
- Create host-loaded pages in tests the way the host does: the page first, its services attached afterwards, host controls
  that save on every change, data that changes later. Assert that nothing is reported to the user in that window.
- Any runtime warning from the code under test (an undefined property, a component that is not ready, a binding
  error) fails the test run.
  The runner inspects diagnostics and exits with failure normally; do not enable `QT_FATAL_WARNINGS`, which
  aborts Qt and generates desktop crash reports. Intentional PluginLogger diagnostics are allowed in dev mode.
- Do not assert source text as a substitute for behaviour; a static check that encodes an assumption hides the bug.
- Tests mirror the source structure. Tests that need fresh state reset it in setup; no state leaks between tests.
- Every bug fix and every rule above gets a test or an audit that would have caught it.
- Keep the whole suite green before finishing any change.
- All test file names should have the pattern <tested_file_name>.test.<tested_file_extension>, test helpers are excluded.
- Test folders: `tests/Unit` (pure logic, Node tests), `tests/Integration` (real QML and script tests; `tests/Integration/Live`
  holds the opt-in live tests), `tests/Audits` (static audits, and the lint and format tools), and `tests/Helpers` (shared helpers
  and host stand-ins). `tests/Audits/TestStructure.test.js` checks the naming and placement rules above.

## 11. Running the checks

From the repository root, run:

```sh
node tests/Audits/Lint.js
node tests/RunAll.js
```

To format every QML, JavaScript, JSON, Markdown, and shell file under `src`, `tests`, `support`, and the root, run:

```sh
npm exec --yes --package=prettier -- node tests/Audits/Format.js
```

Add `--check` to check formatting without changing source files. QML is formatted with `qmlformat` (settings in
`.qmlformat.ini`) and every result is verified to keep its meaning; a file whose meaning would change is reported and
left unchanged. JavaScript, JSON, and Markdown use Prettier (settings in `.prettierrc.json`), and QML JavaScript
directives are preserved automatically. Shell scripts use `shfmt -i 4 -ci`. Run lint and tests afterwards.

Formatting and lint tools must be on PATH:

- `qmlformat`, from the Qt 6 installation (the formatter and lint both need Qt 6).
- `shfmt`, installed with `python3 -m pip install --user shfmt-py`.
- `shellcheck`, installed with `python3 -m pip install --user shellcheck-py`.
- `jq`, from the system package manager.

Lint checks provider contracts, QML language-server warnings and errors, JavaScript syntax, shell scripts, and jq
filters. Shell scripts pass `bash -n` and `shellcheck --shell=bash --severity=style`; jq filters must compile.

The code requirement audit (`tests/Audits/CheckCodeRequirements.js`) checks the rules that a script can decide: header
comments, em dashes, `console` and raw timers, bare errors, global memory, `Dank*` wrappers, undocumented functions,
functions with five or more parameters, abbreviated names, swallowed exceptions, Qt Controls in views, several types in
one QML file, folders with more than ten files, and literal values in JavaScript and QML code: numbers other than 0, 1 and 2,
domain values (lower-case identifiers such as `thread_done`) repeated within one file outside log calls, URLs outside
providers, and local-time calls outside views. A declared default whose whole value is a number, a `*Properties` or
`*Constants` declaration module, and provider URLs are allowed. Test code is checked for numbers other than 0, 1 and 2 in the same way: a test names each number, or uses the product constant it equals. Host stand-ins under `tests/Helpers/HostModules` copy the installed host's own literal values, so they are exempt from that test check. Shell and jq scripts are not checked for literals. Findings that existed when the audit was added are listed in
`tests/Audits/CodeRequirementsBaseline.json`. A new finding fails lint. An entry that no longer occurs also fails lint, so
remove the entry when you fix its violation. Rules that need judgment (comment accuracy, logic in views, layering) are
reviewed by hand.
It requires Node.js, installed Qt 6/Quickshell QML modules, Qt 6 `qmlls`, Qt 6 `qmltestrunner`, `shellcheck`, and `jq`.
Only Qt 6 is used: `tests/RunAll.js` looks for `qmltestrunner6`, `/usr/lib/qt6/bin/qmltestrunner` or
`/usr/lib64/qt6/bin/qmltestrunner`, and accepts a runner only when it links Qt 6. Some systems also ship a Qt 5
`qmltestrunner` on PATH (for example `/usr/bin/qmltestrunner`); it is rejected. Set `QML_TEST_RUNNER` to choose the Qt 6
runner explicitly. The language server is found automatically from the Qt QML VS Code extension, or you can set `QMLLS`
to its executable path. Set `QML_IMPORT_PATH` for a custom QML installation. No npm packages are required. The test suite requires Quickshell and runs headlessly with
isolated cache directories and deterministic provider responses. `node tests/RunAll.js --live` additionally
tests the real providers and requires network access.

The suite also launches an isolated `qs` configuration for native Process and WorkerScript integration checks.
This is required on builds that statically link Quickshell's plugins into its executable. Credential, network and
desktop-notification commands remain deterministic substitutes, and generated cache/config directories are removed
afterwards. The native checks compare main-thread and worker parsing, older-cache loading, typed error transport,
and token store/lookup/removal through actual process stdin/stdout.

The suite also opens an offscreen window using the installed Dux shared widgets, not the UI doubles.
It verifies attached scrollbar synchronization and resizing, controlled selector events, disabled actions,
group membership, cache-command routing, multiline tooltip text, and narrow filter layouts. No screenshots
are captured or stored. The shell sources are taken from `/usr/share/quickshell/dms`, or from the copy a running
Dux shell unpacks under `$XDG_RUNTIME_DIR/dms-shell`. Set `DMS_SOURCE_ROOT` to use another location.

Some Qt builds emit `QObject::connect(QJSEngine, QtObject): invalid nullptr parameter` when starting multiple workers.
The native test runner allows that exact engine diagnostic only if a separate pair of plain echo workers reproduces
it in the same run. All other warnings still fail verification; the plugin's code is absent from that control fixture.

The lint command also prepares the editor imports. After a fresh checkout or a Quickshell update, run it
before opening the editor; `node tests/Audits/PrepareQmlImports.js` prepares only the imports. Reload the QML
language server if it was already running. The workspace settings resolve `qs.*` through the same DMS
interface stand-ins audited by the tests, and Qt/Quickshell through the installed QML directories.

Quickshell has an upstream issue: some versions omit enum information needed by the editor. The lint
command adds the missing information to a local copy for editor use, keeping warning checks enabled.
This workaround leaves the installed package and runtime behavior unchanged.

Production JavaScript libraries use QML's `.pragma` and `.import` syntax, so the workspace associates
them with QML editor mode to avoid false syntax warnings. The lint command checks their directives and
syntax, but does not yet check for issues such as undefined names or unused variables.

## 12. Working method

- Decide, then act: when the rule is clear, apply it everywhere rather than in one place.
- Ask before assuming when a choice changes behaviour; otherwise pick the conventional default and say so.
- When a rule changes, update the tests, the audits, the documentation and the changelog together.
- Report what changed and what was not verified, plainly.

## 13. Follow Dux Shell Plugin Developments Guidance

That can be found at below address:

- [https://duxlabs.dev/docs/dms/plugins-overview](https://duxlabs.dev/docs/dms/plugins-overview)
- [https://duxlabs.dev/docs/dms/plugin-development](https://duxlabs.dev/docs/dms/plugin-development)
- [https://github.com/TMS-Namespace/dms-plugin-registry/blob/master/CONTRIBUTING.md#contributing-a-plugin](https://github.com/TMS-Namespace/dms-plugin-registry/blob/master/CONTRIBUTING.md#contributing-a-plugin)
- [https://duxlabs.dev/docs/contributing-registry](https://duxlabs.dev/docs/contributing-registry)
