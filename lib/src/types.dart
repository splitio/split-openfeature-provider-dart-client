/// Internal types and constants for the Split OpenFeature provider.
///
/// This file is NOT exported from the public API barrel.
library;

/// The literal Split treatment string that means "no flag / evaluation
/// failed". Callers translate this into ErrorCode.flagNotFound.
const controlTreatment = 'control';

/// Error message surfaced when Split returns the control treatment.
/// Exposed as a constant so tests and callers can assert on it exactly.
const controlValueErrorMessage = "Received the 'control' value from Split.";

/// Error message used by track() when trafficType is present but blank or non-String.
/// Exposed as a constant so tests and callers can assert on it exactly.
const invalidTrafficTypeMessage =
    "EvaluationContext requires a non-empty String 'trafficType' attribute.";

/// Error message used when evaluating after the provider was shut down.
const notReadyMessage = 'Split provider has been shut down';

/// Error message used when track() is called without a trafficType.
/// Exposed as a constant so tests and callers can assert on it exactly.
const missingTrafficTypeMessage =
    "track() requires a 'trafficType' attribute on the EvaluationContext. "
    "Call OpenFeatureAPI.setEvaluationContext with a non-empty String "
    "'trafficType' before invoking track().";

/// Internal representation of a targeting key, traffic type, and attributes
/// extracted from an OpenFeature EvaluationContext.
///
/// Used by `evaluation.dart` to call `SplitClient.getTreatmentWithConfig`.
/// Not part of the public API.
final class Consumer {
  const Consumer({
    required this.targetingKey,
    required this.trafficType,
    required this.attributes,
    this.bucketingKey,
  });

  /// Targeting key from the OpenFeature EvaluationContext, if any.
  ///
  /// Currently unused by evaluation: the Split matching key is baked into
  /// the injected SplitFactory. Retained to mirror the JS Consumer shape
  /// and to support a future onContextChanged implementation that compares
  /// against the factory's key. See RESOURCES.md §3.
  final String? targetingKey;

  /// Split traffic type. Nullable; required only when calling track().
  ///
  /// Evaluations (resolve*Value) do not use trafficType — Split's client-side
  /// evaluation ignores it. Present-but-invalid values (non-String, empty,
  /// whitespace-only) are rejected in transformContext. Missing or explicit
  /// null values are allowed; the provider will throw at track() time if
  /// trafficType is still null.
  final String? trafficType;

  /// Trimmed `bucketingKey` attribute when it is a non-blank String, else
  /// null. Used only when the provider binds a Split client (the Split key
  /// is fixed at client creation); never forwarded as an attribute.
  final String? bucketingKey;

  /// Everything on the EvaluationContext other than targetingKey /
  /// trafficType / bucketingKey — forwarded to Split as attributes for
  /// evaluation.
  final Map<String, Object?> attributes;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Consumer &&
          targetingKey == other.targetingKey &&
          trafficType == other.trafficType &&
          bucketingKey == other.bucketingKey &&
          _mapEquals(attributes, other.attributes);

  @override
  int get hashCode => Object.hash(
    targetingKey,
    trafficType,
    bucketingKey,
    _mapHash(attributes),
  );

  @override
  String toString() =>
      'Consumer(targetingKey: $targetingKey, '
      'trafficType: $trafficType, '
      'bucketingKey: $bucketingKey, '
      'attributes: $attributes)';
}

/// Shallow map equality helper for Consumer.attributes.
///
/// Intentionally shallow: nested maps/lists compare by identity.
bool _mapEquals(Map<String, Object?> a, Map<String, Object?> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (final key in a.keys) {
    if (!b.containsKey(key)) return false;
    if (a[key] != b[key]) return false;
  }
  return true;
}

/// Order-independent hash for Consumer.attributes.
///
/// XOR of per-entry hashes to ensure equal maps have equal hashes regardless
/// of iteration order.
int _mapHash(Map<String, Object?> m) {
  var h = 0;
  for (final entry in m.entries) {
    h ^= Object.hash(entry.key, entry.value);
  }
  return h;
}
