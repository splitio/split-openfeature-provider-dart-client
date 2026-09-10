/// Transform OpenFeature EvaluationContext into Split Consumer.
library;

import 'package:openfeature_dart_client_sdk/openfeature_dart_client_sdk.dart';
import 'types.dart';

/// Transforms an OpenFeature EvaluationContext into a Consumer for Split.
///
/// - Consumer.targetingKey ← context.targetingKey (may be null).
/// - Consumer.trafficType ← attributes['trafficType'], nullable:
///   - Missing or explicit null → returns Consumer(trafficType: null).
///   - Present but non-String, empty String, or whitespace-only String →
///     throws OpenFeatureException with ErrorCode.invalidContext and message
///     equal to invalidTrafficTypeMessage.
///   - Valid non-empty String → used verbatim (no trim applied to returned value).
/// - Consumer.attributes ← shallow copy of context.attributes with the
///   'trafficType' key removed. Do NOT deep-clone; do NOT reuse the input
///   map instance (identical() must be false).
///
/// Divergence from the JS reference provider: JS defaults to 'user'. This
/// Dart provider allows null trafficType — it's required only at track() time.
Consumer transformContext(EvaluationContext context) {
  final trafficTypeValue = context.attributes['trafficType'];

  // Validate trafficType if present: MUST be a non-empty String (after trim check).
  // Missing or explicit null is allowed (returns null on Consumer).
  String? trafficType;
  if (trafficTypeValue != null) {
    if (trafficTypeValue is! String || trafficTypeValue.trim().isEmpty) {
      throw OpenFeatureException(
        invalidTrafficTypeMessage,
        errorCode: ErrorCode.invalidContext,
      );
    }
    trafficType = trafficTypeValue;
  }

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
