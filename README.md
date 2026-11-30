# Split OpenFeature Provider for Dart

Adapts the Split Dart client SDK (`splitio_client_side`) to the OpenFeature
[`FeatureProvider`](https://openfeature.dev/docs/reference/concepts/provider)
contract defined by `openfeature_dart_client_sdk`.

## Overview

This provider lets you evaluate Split feature flags through OpenFeature's
standard client-side (static-context) API.

## Getting started

### Add the dependency

Both `openfeature_dart_client_sdk` and `splitio_client_side` are peer packages
and must be declared alongside this provider.

Aligned with `openfeature_dart_client_sdk` 0.0.1 and `splitio_client_side`
2.0.0 (`'>=2.0.0'`, open-ended so new Split releases need no provider bump; the 1.x line is not supported).

```yaml
dependencies:
  split_openfeature_provider_dart_client: ^0.3.0
  openfeature_dart_client_sdk: '>=0.0.1'
  splitio_client_side: '>=2.0.0'
```

### Register the Split provider with OpenFeature

Construct a `SplitFactory`, pass it to `OpenFeatureSplitProvider`, and register
the provider with the OpenFeature API. The provider never constructs its own
factory — the SDK key, config, and initial matching key are the caller's
responsibility.

```dart
import 'package:openfeature_dart_client_sdk/openfeature_dart_client_sdk.dart';
import 'package:split_openfeature_provider_dart_client/split_openfeature_provider_dart_client.dart';
import 'package:splitio_client_side/splitio_client_side.dart'
    show SplitFactory, SplitClientConfig;

Future<void> main() async {
  final splitFactory = SplitFactory.create(
    'CLIENT_SIDE_SDK_KEY',
    SplitClientConfig(),
    'TARGETING_KEY',
  );

  final provider = OpenFeatureSplitProvider(splitFactory);

  // Waits for the Split SDK to become ready or errors on timeout.
  await OpenFeatureAPI.instance.setProviderAndWait(provider);

  final client = OpenFeatureAPI.instance.getClient();
}
```

## Evaluating flags

After registration you use OpenFeature's evaluation API as documented on
[openfeature.dev](https://docs.openfeature.dev/docs/reference/concepts/evaluation-api).

The provider uses one field on every `EvaluationContext` used for
evaluation:

- `targetingKey` — identifies the subject of evaluation.

The `trafficType` and [`bucketingKey`](#bucketing-key) attributes are
reserved by the provider.

`trafficType` is optional on the evaluation context for flag lookups (Split's
client-side evaluation ignores it). It is required only when calling
[`track`](#tracking).

```dart
await OpenFeatureAPI.instance.setEvaluationContextAndWait(
  EvaluationContext(
    targetingKey: 'TARGETING_KEY',
  ),
);

final showBanner = client.getBooleanValue('show_banner', false);
```

### Evaluate with details

Use the `get*Details` variants to retrieve the value alongside variant,
reason, error code, and flag metadata. This provider exposes the raw Split
treatment config JSON string under `flagMetadata['config']`.

```dart
final details = client.getBooleanDetails('bool_flag', false);
final config = details.flagMetadata['config']; // raw JSON string, or ''
```

### Evaluate with attributes

Attributes on the `EvaluationContext` (other than `trafficType` and
`bucketingKey`) are forwarded to Split as evaluation attributes.

```dart
await OpenFeatureAPI.instance.setEvaluationContextAndWait(
  EvaluationContext(
    targetingKey: 'TARGETING_KEY',
    attributes: {
      'plan': 'premium',
      'coupon': 'WELCOME10',
    },
  ),
);

final details = client.getBooleanDetails('bool_flag', false);
```

### Bucketing key

Set `bucketingKey` next to `targetingKey` to have Split bucket on a different
key than the one used for matching (Split key
`Key(matchingKey: targetingKey, bucketingKey: bucketingKey)`):

```dart
await OpenFeatureAPI.instance.setEvaluationContextAndWait(
  EvaluationContext(
    targetingKey: 'user-123',
    attributes: {'bucketingKey': 'account-42'},
  ),
);
```

- `bucketingKey` **requires a targeting key**: without one (or with an empty
  `targetingKey`) it is ignored with a warning and the current Split client is
  kept.
- Changing only `bucketingKey` switches to the Split client for the new key
  (`reconciling` then `contextChanged`), the same as changing the targeting
  key. The initial context (set before the provider) is applied when the
  provider initializes.
- `bucketingKey` is reserved: it is **not** forwarded to Split as an
  attribute. Other spellings (`BucketingKey`, `bucketing_key`) are ordinary
  attributes.
- It is trimmed, and ignored (targeting key used alone) when it is blank or
  not a String. An ignored `bucketingKey` prints a warning with the reason
  (never the value), prefixed with `[split_openfeature_provider]`.
- A value longer than 250 characters is passed to the Split SDK, which
  rejects the key: evaluations return the default value with
  `ErrorCode.flagNotFound` (Split `control`), and the context change fails
  with `'Split SDK ready timed out'` once the SDK ready timeout elapses.
- `track` is unchanged: Split records events for the targeting key only.

### Treatment parsing

The provider maps Split's string treatments to typed OpenFeature values:

| OpenFeature method            | Accepted treatments                                      |
| ----------------------------- | -------------------------------------------------------- |
| `getBooleanValue` / Details   | `'on'`, `'true'` → `true`; `'off'`, `'false'` → `false`  |
| `getStringValue` / Details    | Any Split treatment string                               |
| `getIntegerValue` / Details   | Any string parseable by `int.tryParse`                   |
| `getDoubleValue` / Details    | Any string parseable by `double.tryParse` (NaN rejected) |
| `getStructureValue` / Details | Any JSON object literal (arrays, scalars, `null` rejected) |

Boolean matching is case-insensitive. Numeric parsing accepts `'Infinity'` and
`'-Infinity'` but rejects `'NaN'`. Any treatment that fails to parse surfaces
as an OpenFeature evaluation error with `ErrorCode.parseError`. A Split
`'control'` treatment surfaces as `ErrorCode.flagNotFound`.

## Provider events

The provider emits OpenFeature `ProviderEvent`s driven by the Split SDK
lifecycle:

- `SDK_READY` → `ProviderEventType.ready` (also after a ready timeout, when
  the SDK recovers).
- `SDK_READY_TIMED_OUT` → `ProviderEventType.error`; `initialize` fails.
- Split flag updates → `ProviderEventType.configurationChanged` with the
  changed flag names in `flagsChanged`. Segment/membership updates emit it with
  an empty `flagsChanged`. A kill can emit it twice (the SDK applies the kill
  in place and then re-fetches the flag).
- Targeting-key change → `ProviderEventType.reconciling`, then
  `ProviderEventType.contextChanged` (see below).
- Shutdown while `initialize` or a key change is pending →
  `ProviderEventType.error`; the pending call fails at once.

```dart
final client = OpenFeatureAPI.instance.getClient();
client.addHandler(ProviderEventType.configurationChanged, (details) {
  print('Flags changed: ${details.flagsChanged}');
});
```

## Tracking

`track` forwards to Split's event tracker. The event name must be non-empty
and the current `EvaluationContext` MUST carry a non-empty String
`trafficType` attribute — call `setEvaluationContext` with a valid
`trafficType` before invoking `track()`.

```dart
await OpenFeatureAPI.instance.setEvaluationContextAndWait(
  EvaluationContext(
    targetingKey: 'user-123',
    // trafficType is REQUIRED for track(); must be a non-empty String.
    attributes: {'trafficType': 'account'},
  ),
);

client.track(
  'checkout.completed',
  details: TrackingEventDetails(
    value: 19.99,
    attributes: {'plan': 'pro', 'coupon': 'WELCOME10'},
  ),
);
```

`TrackingEventDetails.value` is a `num?`; integer values are forwarded to
Split as doubles. `attributes` on the details is forwarded as Split event
properties.

If `trafficType` is missing when `track()` is called, the provider throws
`OpenFeatureException(ErrorCode.invalidContext, ...)`. Note that the
OpenFeature client's `track()` is fire-and-forget per spec, so it swallows the
exception; the provider also emits a `print` diagnostic tagged
`[split_openfeature_provider]` so the refusal is observable in the console.

## Reconciling context changes

Calling `OpenFeatureAPI.instance.setEvaluationContextAndWait(newContext)` with
a different `targetingKey` or [`bucketingKey`](#bucketing-key) triggers the
provider's `onContextChanged`. The provider
rebinds to a new Split client for the new key, cancels the previous flag
update subscription, waits for the new client to become ready, and emits
`ProviderEventType.reconciling` then `ProviderEventType.contextChanged`.
A change that keeps the same keys (attributes only), or that has no
`targetingKey`, keeps the current client and emits only
`ProviderEventType.contextChanged`.

If the new client times out before becoming ready, the future returned by
`setEvaluationContextAndWait` completes with an `OpenFeatureException`
(`ErrorCode.general`, `'Split SDK ready timed out'`).

## Shutting down

Call `shutdown` when you're done with the provider (typically only in tests
or in short-lived programs). It cancels the flag update subscription, destroys
the Split factory, and closes the event stream. A pending `initialize` (for
example `setProviderAndWait`) or key change fails at once with
`'Provider has been shut down'`. Evaluations after shutdown return the default
value with `ErrorCode.providerNotReady`.

```dart
await provider.shutdown();
```

## Behavior notes

1. **`trafficType` is required at `track()` time, not evaluation time.**
   Split's client-side evaluation ignores `trafficType`, so it is optional on
   the `EvaluationContext` for `resolve*Value` calls. Calling `track()`
   without a `trafficType` throws
   `OpenFeatureException(ErrorCode.invalidContext, ...)` rather than silently
   defaulting, which would misattribute tracking events across traffic types.
   Present-but-invalid values (non-String, empty String, whitespace-only
   String) are refused at `track()` time and ignored on evaluation. The JS
   web provider defaults a missing traffic type to `user`; this provider
   does not.
2. **No `ready-from-cache` / no update `type` metadata.** The Split Dart
   client SDK does not currently expose an `SDK_READY_FROM_CACHE` equivalent
   or an update-`type` field on flag-change events, so the provider never
   emits `ProviderEventType.stale` and `ready` / `configurationChanged` events
   carry no metadata (`configurationChanged` has only `flagsChanged`).
3. **Stricter treatment parsing than the JS web provider.** JS parses numbers
   with `parseFloat` and objects with `JSON.parse`, so it accepts `'32abc'`
   (→ 32), `'1.5'` for an integer, and JSON arrays or `null` for a structure.
   This provider returns `ErrorCode.parseError` with the default value for
   all of these.
4. **`errorMessage` is wrapped by the OpenFeature SDK.** The OpenFeature Dart
   client SDK sets `errorMessage` to the exception's `toString()`, so a
   provider message such as `Received the 'control' value from Split.` reaches
   handlers as `OpenFeatureException: Received the 'control' value from
   Split. (flagNotFound)`. Match on `errorCode`, not on the message text.

## Platform support

Pure Dart. Runs everywhere `splitio_client_side` runs: Dart VM (server, CLI),
Flutter (Android, iOS, Web, Desktop), and browser-compiled Dart. The provider
package contains no `dart:html`, `dart:io`, or `dart:ffi` imports.

## OpenFeature specification compliance

This provider targets the [OpenFeature specification v0.9.0][spec-v0.9.0].
Section 2 (Provider) conformance:

| Clause | Status | Notes |
| --- | --- | --- |
| 2.1.1 metadata name | Yes | `metadata.name` returns `"split"`. |
| 2.2 flag resolution (all types) | Yes | Boolean / string / integer / double / structure supported. |
| 2.2.5 reason | Yes | Populated as `"TARGETING_MATCH"` for successful evaluations. |
| 2.2.9 flag metadata | Yes | Raw Split treatment config JSON exposed under `flagMetadata['config']`. |
| 2.3.1 provider hooks mechanism | Yes | Empty hook list; no provider-managed hooks. |
| 2.4.1 `initialize` with `domain` | Yes | Signature accepts `domain`; provider is not domain-scoped. |
| 2.5.1–2.5.3 shutdown | Yes | Idempotent; provider rejects `initialize` after shutdown. |
| 2.6.1 `onContextChanged` | Yes | Reconciles by rebinding to a new Split client for the new targeting key. |
| 2.7.1 tracking | Yes | `track` forwards to Split, requires a `trafficType` attribute. |
| 2.8.1–2.8.4 provider events | Yes | Emits `PROVIDER_READY`, `PROVIDER_ERROR`, `PROVIDER_CONFIGURATION_CHANGED`, `PROVIDER_RECONCILING`, and `PROVIDER_CONTEXT_CHANGED`. |
| `PROVIDER_STALE` | Not emitted | The Split Dart client SDK does not expose a `SDK_READY_FROM_CACHE` signal today. |

[spec-v0.9.0]: https://github.com/open-feature/spec/tree/v0.9.0

## License

Licensed under the Apache License, Version 2.0. See
[Apache License](http://www.apache.org/licenses/).
