# OpenFeature Dart Provider — Development Resources

This document is the entry point for any agent developing the **Split OpenFeature
Provider for Dart** in this repository. It catalogues every external repo, file,
concept, and doc that you need to keep in mind. Read it end-to-end before
starting any implementation task.

---

## 1. What we are building

The goal is to publish a Dart package (working name: **`split_openfeature_provider_dart_client`**)
that implements the OpenFeature `FeatureProvider` interface on top of the Split
Dart client SDK. Consumers will use it exactly the way the JS/browser provider is
used today: instantiate a Split SDK factory, pass it to the OpenFeature provider,
register the provider with the OpenFeature API, and evaluate flags via the
OpenFeature client.

The provider MUST follow the OpenFeature "provider" contract as documented at
<https://openfeature.dev/docs/reference/concepts/provider>, and MUST be aligned
with the semantics implemented by our reference JS provider (see §3).

**Paradigm:** static-context / client-side. The Dart OpenFeature SDK we depend on
is a client-side (static-context) SDK — the same paradigm the JS `web-sdk` uses.

---

## 2. Repository layout on this machine

All paths below are absolute and were verified on 2026-09-02.

| Purpose | Absolute path |
| --- | --- |
| **This repo** — where the provider will live | `/Users/emmanuelzamora/projects/split-openfeature-provider-dart-client/` |
| **Split Dart client SDK** (the SDK to be wrapped) | `/Users/emmanuelzamora/projects/harness/dart-client/` |
| **Testing app** — will consume the provider under `/openfeature` | `/Users/emmanuelzamora/projects/harness/testing-dart-client/` |
| **Reference: JS web provider** (mirror this design) | `/Users/emmanuelzamora/projects/split-openfeature-provider-web-js/` |
| **Reference: OpenFeature Dart client SDK** (the OF SDK) | `/Users/emmanuelzamora/projects/dart-server-sdk/packages/openfeature_dart_client_sdk/` |
| **Reference: OpenFeature Dart server SDK** (sibling package) | `/Users/emmanuelzamora/projects/dart-server-sdk/packages/openfeature_dart_server_sdk/` |

> Note: the user said "they are under /harness folder" — `dart-client` and
> `testing-dart-client` are indeed under `harness/`, but `dart-server-sdk` and
> `split-openfeature-provider-web-js` are one level up, directly under
> `/Users/emmanuelzamora/projects/`. Use the absolute paths above; don't assume a
> flat sibling layout.

---

## 3. Reference: JS Web Provider (design source of truth)

Path: `/Users/emmanuelzamora/projects/split-openfeature-provider-web-js/`

This is the template we are porting. Read these files carefully — the Dart
provider must expose the same behavior surface-for-surface where the Dart SDK
supports it.

- `src/index.ts` — barrel export.
- `src/lib/js-split-provider.ts` — **the main provider class** `OpenFeatureSplitProvider`.
  Constructor takes a `SplitIO.IBrowserSDK` factory. Implements `initialize`,
  `onContextChange`, `resolveBooleanEvaluation`, `resolveStringEvaluation`,
  `resolveNumberEvaluation`, `resolveObjectEvaluation`, `track`, `onClose`.
- `src/lib/context.ts` — `transformContext` extracts `targetingKey` and
  `trafficType` and treats everything else as `attributes`.
- `src/lib/evaluation.ts` — calls `client.getTreatmentWithConfig` and maps
  `control` treatment to `FlagNotFoundError`.
- `src/lib/events.ts` — bridges Split SDK events (`SDK_READY`, `SDK_UPDATE`,
  `SDK_READY_FROM_CACHE`, `SDK_READY_TIMED_OUT`) to OpenFeature events (`Ready`,
  `ConfigurationChanged`, `Stale`). Metadata is forwarded.
- `src/lib/parsers.ts` — parses Split's string treatments into `bool`, `number`,
  and `JsonValue`, throwing `ParseError` on invalid formats.
- `src/lib/types.ts` — `CONTROL_TREATMENT = 'control'` and the `Consumer` shape.
- `README.md` — user-facing setup and usage. The Dart README should mirror this.

**Key design choices to carry over:**

1. **Injection style.** The consumer constructs a Split factory and passes it
   into the provider constructor. The provider itself never constructs a
   Split factory. In Dart the constructor will take a `SplitFactory`
   (from `package:splitio_client_side/splitio_client_side.dart`).
2. **`control` = flag not found.** Any evaluation that returns the Split
   `'control'` treatment must surface as `ErrorCode.flagNotFound`.
3. **Boolean parsing.** `'on' | 'true'` → `true`; `'off' | 'false'` → `false`;
   anything else → `ParseError`.
4. **Numeric / object parsing.** Numbers come from `num.tryParse`; objects from
   `jsonDecode` with a type-check. Failures throw `ParseError`.
5. **Attributes.** Everything on the evaluation context that isn't
   `targetingKey` or `trafficType` becomes Split "attributes".
6. **Traffic type.** REQUIRED. The Dart provider does NOT default the
   traffic type; missing, null, non-String, empty, or whitespace-only
   `trafficType` values cause `transformContext` to throw
   `OpenFeatureException(invalidTrafficTypeMessage, errorCode: ErrorCode.invalidContext)`.
   This is an intentional divergence from the JS provider (which defaults
   to `'user'`); silently defaulting can mask misconfigured contexts and
   produce wrong evaluations against Split's traffic-type-scoped rollouts.
7. **Config metadata.** The Split `config` field is exposed under
   `flagMetadata['config']` as a raw JSON string.
8. **Events.** `SDK_READY` → `ProviderEvents.Ready`; `SDK_UPDATE` →
   `ProviderEvents.ConfigurationChanged` (forwarding `type` and flag `names`);
   `SDK_READY_FROM_CACHE` → `ProviderEvents.Stale`.
9. **Tracking.** Provider implements `TrackingProvider`; needs non-empty
   event name; passes through `value` and `properties`.
10. **Close.** `onClose` (Dart: `shutdown`) destroys the factory.

---

## 4. Reference: OpenFeature Dart Client SDK

Path: `/Users/emmanuelzamora/projects/dart-server-sdk/packages/openfeature_dart_client_sdk/`

This is the OF SDK our provider depends on. Package name:
`openfeature_dart_client_sdk`.

**Public surface** (from `lib/openfeature_dart_client_sdk.dart`):

- `provider.dart` — the interfaces to implement:
  - `FeatureProvider` (required)
  - `InitializableProvider` (optional `initialize`)
  - `ShutdownProvider` (optional `shutdown`)
  - `ContextReconciliationProvider` (optional `onContextChanged`)
  - `ProviderEventSource` (optional — required alongside `InitializableProvider`
    and `ContextReconciliationProvider`; exposes `Stream<ProviderEvent> events`)
  - `TrackingProvider` (optional `track`)
  - `ProviderHooks`, `DomainScopedProvider` (probably N/A here)
- `details.dart` — `ResolutionDetails<T>`, `FlagEvaluationDetails<T>`,
  `EvaluationOptions`, `FlagValueType`.
- `error.dart` — `ErrorCode`, `OpenFeatureException`.
- `evaluation_context.dart` — `EvaluationContext`.
- `events.dart` — `ProviderEvent`, `ProviderEventType`
  (`ready | configurationChanged | error | stale | reconciling | contextChanged`).
- `hooks.dart` — `Hook`, `HookContext`, `HookHints`.
- `metadata.dart` — `ProviderMetadata`, `ClientMetadata`.
- `in_memory_provider.dart` — a working `FeatureProvider` + `ProviderEventSource`
  implementation. **Read it — it is the smallest complete example** of the
  contract we must implement.
- `api.dart` — the API + client. Notice: `OpenFeatureAPI.instance.setProviderAndWait(provider)`
  drives our `initialize` and awaits a `ready`/`error` event on our
  `ProviderEventSource` stream. If we expose `initialize()`, we MUST also expose
  the `events` stream.

**Method mapping (JS → Dart):**

| JS provider method | Dart provider method |
| --- | --- |
| `resolveBooleanEvaluation` | `resolveBooleanValue` |
| `resolveStringEvaluation` | `resolveStringValue` |
| `resolveNumberEvaluation` | `resolveIntegerValue` **and** `resolveDoubleValue` (Dart has both) |
| `resolveObjectEvaluation` | `resolveStructureValue` returning `Map<String, Object?>` |
| `track` | `track` (with `TrackingEventDetails`) |
| `onContextChange` | `onContextChanged` |
| `onClose` | `shutdown` |
| `initialize` | `initialize` |

Return types are synchronous (`ResolutionDetails<T>`, not `Future`).

---

## 5. Reference: Split Dart Client SDK (`dart-client`)

Path: `/Users/emmanuelzamora/projects/harness/dart-client/`

This is the SDK the provider wraps. Package the provider will depend on:
**`splitio_client_side`** (path: `packages/splitio_client_side/`).

Public API (from `packages/splitio_client_side/lib/splitio_client_side.dart`):

```dart
export 'package:splitio_commons/splitio_commons.dart';
export 'src/internal/split_factory.dart';   // SplitFactory
export 'src/internal/split_manager.dart';
export 'src/internal/user_consent.dart';
export 'src/client/split_client.dart' show SplitClient;
```

Key types you'll use:

- `SplitFactory` (abstract, `SplitFactory.create(sdkKey, config, key)`),
  exposes:
  - `SplitClient client([Object? key])`
  - `Future<void> destroy()`
- `SplitClient` — evaluation surface:
  - `String getTreatment(String flag, {Map<String, Object?>? attributes, EvaluationOptions? opts})`
  - `EvaluationResult getTreatmentWithConfig(...)` where
    `EvaluationResult { String treatment; String? config; }`
  - `bool track(String eventType, String trafficType, {double? value, Map<String, Object?>? properties})`
  - `Future<void> whenReady()`
  - `Future<void> whenTimeout()`
  - `Stream<List<String>> whenUpdated()` — analogous to `SDK_UPDATE`
  - `Future<void> destroy()`
- `Key { String matchingKey; String? bucketingKey; }`
- `SplitClientConfig` (from `splitio_commons`) — SDK configuration.
- `EvaluationOptions`, `EvaluationResult` (from `splitio_commons`).

**Injection contract to mirror the JS provider:** the OpenFeature provider
constructor accepts a **fully-constructed `SplitFactory`**. Users build it and
hand it in — the provider does not own SDK-key/config concerns.

```dart
final splitFactory = SplitFactory.create(sdkKey, config, matchingKey);
final provider = OpenFeatureSplitProvider(splitFactory);
await OpenFeatureAPI.instance.setProviderAndWait(provider);
```

**Readiness events:** the Split Dart client SDK does NOT expose a public event
enum like the JS `SDK_READY_FROM_CACHE` today. Use `whenReady()` /
`whenTimeout()` futures to drive `ProviderEvents.ready` / error, and
`whenUpdated()` stream to drive `ProviderEvents.configurationChanged` with the
list of updated flag names. If a "ready from cache" hook is needed, check
`whenUpdated`/rule-store state at init time; otherwise omit the `Stale` mapping
until the SDK exposes it.

---

## 6. Reference: testing app (`testing-dart-client`)

Path: `/Users/emmanuelzamora/projects/harness/testing-dart-client/`

This is the QOS/Selenium-driven browser harness that will consume the provider
under the `/openfeature` root.

Important files:

- `pubspec.yaml` — already depends on `openfeature_dart_client_sdk` (path)
  and `splitio_client_side`. The provider will be added here (path dep) when
  ready.
- `web/openfeature/` — page-per-endpoint UI for OpenFeature:
  `getboolean.html`, `getstring.html`, `getinteger.html`, `getdouble.html`,
  `getobject.html`, `track.html`, `automation.html`, `version.html`,
  `config.html`.
- `web/openfeature/main.dart` — bootstraps the OpenFeature API, loads
  `/config.json`, builds a provider (falls back to `InMemoryProvider`), and
  wires page handlers.
- `web/openfeature/split_provider.dart` — **placeholder builder** currently
  throwing `UnsupportedError`. When the provider package lands, this file will
  import `package:split_openfeature_provider_dart_client/...` and return a real
  provider from `apiKey`, `matchingKey`, and `flavourConfig` in
  `config.json`.
- `web/openfeature/of_context.dart` — shared context object passed to each page
  (client, ready future, targeting key, provider name, sdk version).
- `web/openfeature/pages/` — one file per endpoint page, each with `install(ctx)`.

Contract the provider needs to satisfy for this harness:

1. Package name: `split_openfeature_provider_dart_client`, exported class
   `OpenFeatureSplitProvider` (name to be confirmed, but expected).
2. Constructor accepts a `SplitFactory`.
3. `setProviderAndWait` must complete once the underlying SDK is ready OR must
   throw on timeout — the harness surfaces the error and falls back to
   in-memory.
4. All five resolve methods return proper `ResolutionDetails`, with the boolean
   parser mapping `on/off`/`true/false`.
5. `track(name, ctx, details)` must proxy `value` and `properties` through to
   `SplitClient.track`.

---

## 7. OpenFeature spec references

- **Provider concept:** <https://openfeature.dev/docs/reference/concepts/provider>
- **Evaluation API:** <https://docs.openfeature.dev/docs/reference/concepts/evaluation-api>
- **Evaluation context:** <https://docs.openfeature.dev/docs/reference/concepts/evaluation-context>
- **Provider event details:** <https://openfeature.dev/specification/types#provider-event-details>
- **Dart SDK entry on openfeature.dev:**
  `openfeature.dev/docs/reference/sdks/server/dart.mdx` (mirror on this machine at
  `/Users/emmanuelzamora/projects/openfeature/openfeature.dev/docs/reference/sdks/server/dart.mdx`).

The OpenFeature spec version we conform to is whatever `openfeature_dart_client_sdk`
currently implements (client-side / static context). Do not implement
server-side (dynamic context) semantics.

---

## 8. Non-goals / open questions

- **Server-side Dart:** out of scope for v1. If needed later, mirror this doc
  for the sibling `openfeature_dart_server_sdk` package.
- **Flutter platform channels:** the JS provider is browser-only; the Dart
  provider stays pure Dart and works wherever `splitio_client_side` works.
- **SDK_READY_FROM_CACHE mapping:** the Split Dart client SDK doesn't expose
  the same event today. Decide whether to emit `Stale` from
  `RuleStore.loadLocal()` completing before `whenReady` — needs a design
  decision before implementation.
- **Impressions listener wiring:** the JS provider doesn't touch impressions.
  Dart shouldn't either — the underlying SDK handles it.

---

## 9. Suggested build sequence for the developing agent

1. Scaffold the Dart package (`pubspec.yaml`, `analysis_options.yaml`,
   `lib/split_openfeature_provider_dart_client.dart` barrel).
2. Add path deps on `openfeature_dart_client_sdk` and `splitio_client_side`.
3. Port `types.ts` → `types.dart` (`Consumer`, `controlTreatment`).
4. Port `context.ts` → `context.dart` (`transformContext`).
5. Port `parsers.ts` → `parsers.dart` (boolean / number / json object).
6. Port `evaluation.ts` → `evaluation.dart` (calls
   `SplitClient.getTreatmentWithConfig`, maps `control` → `flagNotFound`).
7. Port `events.ts` → `events.dart` bridging `whenReady` / `whenTimeout` /
   `whenUpdated` to a `StreamController<ProviderEvent>`.
8. Port `js-split-provider.ts` → `provider.dart` implementing
   `FeatureProvider` + `InitializableProvider` + `ShutdownProvider` +
   `ContextReconciliationProvider` + `ProviderEventSource` + `TrackingProvider`.
9. Wire package into `testing-dart-client/pubspec.yaml` and replace
   `web/openfeature/split_provider.dart` with a real constructor call.
10. Test each page under `/openfeature/...` in the QOS/Selenium harness.

---

## 10. Style / project rules

- Pure Dart (no `dart:html`) inside the provider package. The provider must be
  usable from both browser and non-browser Dart apps.
- Public API narrow: export only `OpenFeatureSplitProvider`; keep parsers,
  context, and event bridging internal (`src/`).
- Match the file layout of the JS provider (`lib/src/{types,context,parsers,evaluation,events,provider}.dart`).
- Follow existing style conventions from `openfeature_dart_client_sdk` (final
  classes, sealed interfaces where the SDK uses them, `library;` directives).
- No `dynamic` in the public API. Prefer `Object?`.
- No dependency on `dart:mirrors` or code generation.

---

_Last updated: 2026-09-02._
