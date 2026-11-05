/// Transform OpenFeature EvaluationContext into Split Consumer.
library;

import 'package:openfeature_dart_client_sdk/openfeature_dart_client_sdk.dart';
import 'types.dart';

/// Transforms an OpenFeature EvaluationContext into a Consumer for Split.
///
/// - Consumer.targetingKey ← context.targetingKey (may be null).
/// - Consumer.trafficType ← attributes['trafficType'] only when it is a
///   non-blank String (used verbatim, no trim). Missing, null, blank or
///   non-String values yield null. This function NEVER throws and never
///   logs: it runs on every evaluation, and Split ignores trafficType on
///   evaluation. track() validates the raw value itself.
/// - Consumer.attributes ← shallow copy of context.attributes with the
///   'trafficType' key removed. Do NOT deep-clone; do NOT reuse the input
///   map instance (identical() must be false).
///
/// Divergence from the JS reference provider: JS defaults to 'user'. This
/// Dart provider allows null trafficType — it's required only at track() time.
Consumer transformContext(EvaluationContext context) {
  final trafficTypeValue = context.attributes['trafficType'];

  final trafficType =
      trafficTypeValue is String && trafficTypeValue.trim().isNotEmpty
      ? trafficTypeValue
      : null;

  // Build attributes map without the 'trafficType' key.
  // Shallow copy — do NOT reuse the input map instance.
  final attributes = Map<String, Object?>.from(context.attributes);
  attributes.remove('trafficType');

  return Consumer(
    targetingKey: context.targetingKey,
    trafficType: trafficType,
    attributes: attributes,
  );
}
