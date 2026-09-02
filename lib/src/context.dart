/// Transform OpenFeature EvaluationContext into Split Consumer.
library;

import 'package:openfeature_dart_client_sdk/openfeature_dart_client_sdk.dart';
import 'types.dart';

/// Transforms an OpenFeature EvaluationContext into a Consumer for Split.
///
/// - Consumer.targetingKey ← context.targetingKey (may be null).
/// - Consumer.trafficType ← attributes['trafficType']; MUST be a String and
///   MUST be non-empty after trim. Missing / null / non-String / empty /
///   whitespace-only → throws OpenFeatureException with
///   ErrorCode.invalidContext and message equal to invalidTrafficTypeMessage.
///   The value is used verbatim (no trimming applied to the returned value).
/// - Consumer.attributes ← shallow copy of context.attributes with the
///   'trafficType' key removed. Do NOT deep-clone; do NOT reuse the input
///   map instance (identical() must be false).
///
/// Divergence from the JS reference provider: JS falls back to a
/// defaultTrafficType parameter (default 'user'). Dart intentionally
/// requires trafficType — silent defaulting can mask misconfigured
/// contexts and produce wrong evaluations.
Consumer transformContext(EvaluationContext context) {
  final trafficTypeValue = context.attributes['trafficType'];

  // Validate trafficType: MUST be a non-empty String (after trim check).
  if (trafficTypeValue == null ||
      trafficTypeValue is! String ||
      trafficTypeValue.trim().isEmpty) {
    throw OpenFeatureException(
      invalidTrafficTypeMessage,
      errorCode: ErrorCode.invalidContext,
    );
  }

  // Build attributes map without the 'trafficType' key.
  // Shallow copy — do NOT reuse the input map instance.
  final attributes = Map<String, Object?>.from(context.attributes);
  attributes.remove('trafficType');

  return Consumer(
    targetingKey: context.targetingKey,
    trafficType: trafficTypeValue,
    attributes: attributes,
  );
}
