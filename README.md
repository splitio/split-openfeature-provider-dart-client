# Split OpenFeature Provider for Dart

Adapts the Split Dart client SDK (`splitio_client_side`) to the OpenFeature
[`FeatureProvider`](https://openfeature.dev/docs/reference/concepts/provider)
contract defined by `openfeature_dart_client_sdk`.

## Overview

This provider lets you evaluate Split feature flags through OpenFeature's
standard client-side (static-context) API. It is a Dart port of Split's
[JavaScript web provider](https://github.com/splitio/split-openfeature-provider-web-js),
matching its behavior surface-for-surface where the Dart SDK supports it. See
the "Divergences from the JS provider" section below for the two documented
differences.

## Getting started

### Add the dependency

Both `openfeature_dart_client_sdk` and `splitio_client_side` are peer packages
and must be declared alongside this provider.

```yaml
dependencies:
  split_openfeature_provider_dart_client: ^0.0.1
  openfeature_dart_client_sdk: ^0.0.1-beta.1
  splitio_client_side: ^1.0.0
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

The provider requires two fields on every `EvaluationContext` used for
evaluation:

- `targetingKey` — identifies the subject of evaluation.
- `trafficType` — REQUIRED attribute (see the divergences section). Common
  values are `'user'` or `'account'`.

```dart
await OpenFeatureAPI.instance.setEvaluationContextAndWait(
  EvaluationContext(
    targetingKey: 'TARGETING_KEY',
    attributes: {'trafficType': 'account'},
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

Attributes on the `EvaluationContext` (other than `trafficType`) are forwarded
to Split as evaluation attributes.

```dart
await OpenFeatureAPI.instance.setEvaluationContextAndWait(
  EvaluationContext(
    targetingKey: 'TARGETING_KEY',
    attributes: {
      'trafficType': 'account',
      'plan': 'premium',
      'coupon': 'WELCOME10',
    },
  ),
);

final details = client.getBooleanDetails('bool_flag', false);
```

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

- `SDK_READY` → `ProviderEventType.ready`.
- Split flag/segment updates → `ProviderEventType.configurationChanged` with
  the changed flag names in `flagsChanged`.

```dart
final client = OpenFeatureAPI.instance.getClient();
client.addHandler(ProviderEventType.configurationChanged, (details) {
  print('Flags changed: ${details.flagsChanged}');
});
```

## Tracking

`track` forwards to Split's event tracker. The event name must be non-empty
and the current context must have a valid `trafficType`.

```dart
await OpenFeatureAPI.instance.setEvaluationContextAndWait(
  EvaluationContext(
    targetingKey: 'user-123',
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

## Reconciling context changes

Calling `OpenFeatureAPI.instance.setEvaluationContextAndWait(newContext)` with
a different `targetingKey` triggers the provider's `onContextChanged`. The provider
rebinds to a new Split client for the new key, cancels the previous flag
update subscription, waits for the new client to become ready, and emits
`ProviderEventType.configurationChanged`.

If the new client times out before becoming ready, the future returned by
`setEvaluationContextAndWait` completes with an `OpenFeatureException`
(`ErrorCode.general`, `'Split SDK ready timed out'`).

## Shutting down

Call `shutdown` when you're done with the provider (typically only in tests
or in short-lived programs). It cancels the flag update subscription, destroys
the Split factory, and closes the event stream.

```dart
await provider.shutdown();
```

## Divergences from the JS provider

Two intentional differences from `split-openfeature-provider-web-js`:

1. **`trafficType` is required.** The JS provider defaults `trafficType` to
   `'user'` when a context omits it. This provider throws
   `OpenFeatureException(ErrorCode.invalidContext, ...)` instead. Silently
   defaulting can mask misconfigured contexts and produce incorrect
   evaluations against Split's traffic-type-scoped rollouts.
2. **No `ready-from-cache` / no update `type` metadata.** The Split Dart
   client SDK does not currently expose an `SDK_READY_FROM_CACHE` equivalent
   or an update-`type` field on flag-change events, so the provider never
   emits `ProviderEventType.stale` and the `configurationChanged` event
   carries only `flagsChanged` (no `metadata['type']`).

## Platform support

Pure Dart. Runs everywhere `splitio_client_side` runs: Dart VM (server, CLI),
Flutter (Android, iOS, Web, Desktop), and browser-compiled Dart. The provider
package contains no `dart:html`, `dart:io`, or `dart:ffi` imports.

## License

Licensed under the Apache License, Version 2.0. See
[Apache License](http://www.apache.org/licenses/).
