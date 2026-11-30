/// Pure helpers for the reserved `bucketingKey` context attribute: read and
/// validate it, build the Split key, compare keys.
///
/// This file is NOT exported from the public API barrel.
library;

import 'package:openfeature_dart_client_sdk/openfeature_dart_client_sdk.dart';
import 'package:splitio_client_side/splitio_client_side.dart' show Key;

import 'types.dart';

/// Name of the reserved context attribute. Exact, case-sensitive match only.
const bucketingKeyAttribute = 'bucketingKey';

/// Result of reading the `bucketingKey` attribute: the trimmed [value], or
/// the [reason] it cannot be used. Both are null when it is absent.
/// The reason never includes the value.
typedef BucketingKeyRead = ({String? value, String? reason});

/// Reads a raw `bucketingKey` attribute value.
///
/// Absent / null → absent; not a String → invalid; blank after trim →
/// invalid; otherwise the trimmed value. Length is left to the Split SDK.
BucketingKeyRead readBucketingKey(Object? raw) {
  if (raw == null) return (value: null, reason: null);
  if (raw is! String) return (value: null, reason: 'it is not a string');
  final value = raw.trim();
  if (value.isEmpty) return (value: null, reason: 'it is blank');
  return (value: value, reason: null);
}

/// Warning for a `bucketingKey` in [context] that will not be used, or null
/// when there is nothing to report. Names the reason only, never the value.
String? bucketingKeyWarning(EvaluationContext context) {
  final read = readBucketingKey(context.attributes[bucketingKeyAttribute]);
  final hasTargetingKey = context.targetingKey?.isNotEmpty ?? false;
  if (read.reason != null) {
    return 'bucketingKey ignored because ${read.reason}'
        '${hasTargetingKey ? '; using the targeting key only' : ''}.';
  }
  if (read.value != null && !hasTargetingKey) {
    return 'bucketingKey ignored because the context has no targetingKey.';
  }
  return null;
}

/// Effective Split key for [consumer]: `Key(matchingKey, bucketingKey)`, or
/// `Key(matchingKey)` without a bucketing key (the SDK caches it under the
/// same client as the plain string). Null when there is no targeting key;
/// an empty targeting key counts as missing.
Key? toSplitKey(Consumer consumer) {
  final targetingKey = consumer.targetingKey;
  if (targetingKey == null || targetingKey.isEmpty) return null;
  return Key(matchingKey: targetingKey, bucketingKey: consumer.bucketingKey);
}
