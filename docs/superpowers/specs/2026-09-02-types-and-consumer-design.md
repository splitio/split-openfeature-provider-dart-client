# Design: `lib/src/types.dart` — `Consumer` + control constants

**Date:** 2026-09-02
**Jira:** FME-18839
**Status:** Approved — ready for implementation

## Context

First real port from the JS reference provider
(`/Users/emmanuelzamora/projects/split-openfeature-provider-web-js/src/lib/types.ts`).
Corresponds to step 3 in `RESOURCES.md` §9 (Suggested build sequence).

`types.dart` is the seed for two later modules:

- `context.dart` — produces a `Consumer` from an OpenFeature `EvaluationContext`.
- `evaluation.dart` — consumes a `Consumer`, calls
  `SplitClient.getTreatmentWithConfig`, and maps the `control` treatment to
  `ErrorCode.flagNotFound` using `controlValueErrorMessage`.

`Consumer` and both constants are **internal**: they live in `lib/src/` and are
NOT re-exported from the barrel (`lib/split_openfeature_provider_dart_client.dart`).
This preserves the "narrow public API" rule in `AGENTS.md`.

## Reference (JS)

```ts
// split-openfeature-provider-web-js/src/lib/types.ts
export type Consumer = {
  targetingKey: string | undefined;
  trafficType: string;
  attributes: SplitIO.Attributes;
};

export const CONTROL_TREATMENT = 'control';
export const CONTROL_VALUE_ERROR_MESSAGE =
  "Received the 'control' value from Split.";
```

`SplitIO.Attributes` is a `{ [k: string]: string | number | boolean | ... }`;
the Dart equivalent from `splitio_commons` is
`typedef Attributes = Map<String, Object?>;`.

## Design

### `Consumer`

Modeled as a `final class` with value-equality (not a record typedef).
Rationale: value equality is required for clean assertions in
`context_test.dart` later (`expect(actual, equals(Consumer(...)))`), and the
class carries per-field doc comments a record typedef cannot.

```dart
final class Consumer {
  const Consumer({
    required this.targetingKey,
    required this.trafficType,
    required this.attributes,
  });

  /// Targeting key from the OpenFeature EvaluationContext, if any.
  ///
  /// Currently unused by evaluation: the Split matching key is baked into
  /// the injected SplitFactory. Retained to mirror the JS Consumer shape
  /// and to support a future onContextChanged implementation that compares
  /// against the factory's key. See RESOURCES.md §3.
  final String? targetingKey;

  /// Split traffic type; defaults to 'user' when transformContext produces
  /// a Consumer for a context that does not specify one.
  final String trafficType;

  /// Everything on the EvaluationContext other than targetingKey /
  /// trafficType — forwarded to Split as attributes for evaluation.
  final Map<String, Object?> attributes;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Consumer &&
          targetingKey == other.targetingKey &&
          trafficType == other.trafficType &&
          _mapEquals(attributes, other.attributes);

  @override
  int get hashCode => Object.hash(
        targetingKey,
        trafficType,
        _mapHash(attributes),
      );

  @override
  String toString() =>
      'Consumer(targetingKey: $targetingKey, '
      'trafficType: $trafficType, '
      'attributes: $attributes)';
}
```

Private helpers (also in `types.dart`, top-level, not exported):

```dart
bool _mapEquals(Map<String, Object?> a, Map<String, Object?> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (final key in a.keys) {
    if (!b.containsKey(key)) return false;
    if (a[key] != b[key]) return false;
  }
  return true;
}

int _mapHash(Map<String, Object?> m) {
  // Order-independent hash: XOR of per-entry hashes.
  var h = 0;
  for (final entry in m.entries) {
    h ^= Object.hash(entry.key, entry.value);
  }
  return h;
}
```

Attribute equality is intentionally shallow (`a[key] != b[key]`). Nested
maps/lists in attributes will compare by identity, matching how they'll be
passed through to Split (which also does not deep-clone).

### Constants

Top-level, `lowerCamelCase` — Dart lint expects this and `AGENTS.md`'s
"Important Folders" table already refers to `controlTreatment`.

```dart
/// The literal Split treatment string that means "no flag / evaluation
/// failed". Callers translate this into ErrorCode.flagNotFound.
const controlTreatment = 'control';

/// Error message surfaced when Split returns the control treatment.
/// Exposed as a constant so tests and callers can assert on it exactly.
const controlValueErrorMessage = "Received the 'control' value from Split.";
```

### Barrel export

`lib/split_openfeature_provider_dart_client.dart` is NOT modified. Neither
`Consumer` nor either constant is part of the public API surface. The barrel
currently only holds a stub `OpenFeatureSplitProvider` class; that stub stays
until `provider.dart` lands.

## Tests

`test/types_test.dart` — written first (RED), then implementation (GREEN).

### Test cases

1. **`controlTreatment` value.** Asserts it equals `'control'` exactly.
2. **`controlValueErrorMessage` value.** Asserts it equals
   `"Received the 'control' value from Split."` exactly (matches JS).
3. **`Consumer` equality — identical fields.** Two `Consumer`s built with the
   same targetingKey / trafficType / attributes compare equal AND have equal
   hashCodes.
4. **`Consumer` inequality — different targetingKey.** Same trafficType /
   attributes, different targetingKey → not equal.
5. **`Consumer` inequality — different trafficType.** Same targetingKey /
   attributes, different trafficType → not equal.
6. **`Consumer` inequality — different attributes value.** Same targetingKey /
   trafficType, attributes map differs by one value → not equal.
7. **`Consumer` inequality — different attributes keys.** Same targetingKey /
   trafficType, attributes map differs by which keys are present → not equal.
8. **`Consumer` with null targetingKey.** Constructs and compares correctly.
9. **`Consumer.toString()` smoke test.** Contains `'Consumer('`, the
   `targetingKey`, the `trafficType`, and the attributes' `toString()`.
   Does NOT assert the exact string — leaves formatting flexible.

## Non-goals

- No factory constructors (no `Consumer.fromContext(...)`) — that logic
  belongs in `context.dart` in the next step.
- No `copyWith`. Not needed yet; add only if `context.dart` grows a use for it.
- No JSON (de)serialization. `Consumer` never crosses a wire.
- No public export. If a downstream consumer ever needs `Consumer`, that's a
  separate design conversation.

## File changes

- **New:** `lib/src/types.dart` (~55 LOC including helpers and doc comments).
- **New:** `test/types_test.dart` (~90 LOC, 9 tests).
- **Unchanged:** `lib/split_openfeature_provider_dart_client.dart`,
  `pubspec.yaml`, `analysis_options.yaml`.

## Definition of done

- `dart test` passes (all 9 new tests green).
- `dart analyze` reports no issues.
- `dart format --set-exit-if-changed .` passes.
- LOC of `Consumer` class body is under the 150 soft limit (well under; ~30).
- Barrel file untouched; nothing new appears in the public API surface.
- Commit follows the `feat: [FME-18839]: ...` format with no `Co-Authored-By`
  line.

## Open questions

None. Ready to implement.
