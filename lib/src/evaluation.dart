/// Bridges Split's getTreatmentWithConfig to OpenFeature's ResolutionDetails.
///
/// This file is NOT exported from the public API barrel.
library;

import 'package:openfeature_dart_client_sdk/openfeature_dart_client_sdk.dart';
import 'package:splitio_client_side/splitio_client_side.dart';
import 'types.dart';

/// Evaluates [flagKey] with [client] using [consumer]'s attributes and
/// returns an OpenFeature [ResolutionDetails<String>] carrying the raw
/// Split treatment string.
///
/// Return shape (on success):
///  - value: raw treatment string
///  - variant: same as value (the treatment name)
///  - reason: 'TARGETING_MATCH'
///  - flagMetadata: { 'config': <raw Split config JSON string, or '' when
///    Split returned null config>
///
/// Throws [OpenFeatureException] with [ErrorCode.flagNotFound] when:
///  - [flagKey] is empty (message: 'flagKey must be a non-empty string')
///  - Split returns the control treatment (message: [controlValueErrorMessage])
///
/// [consumer.targetingKey] is currently unused; the Split matching key
/// lives on the injected SplitFactory. See RESOURCES.md §3.
ResolutionDetails<String> evaluateTreatment(
  SplitClient client,
  String flagKey,
  Consumer consumer,
) {
  if (flagKey.isEmpty) {
    throw OpenFeatureException(
      'flagKey must be a non-empty string',
      errorCode: ErrorCode.flagNotFound,
    );
  }
  final result = client.getTreatmentWithConfig(
    flagKey,
    attributes: consumer.attributes,
  );
  if (result.treatment == controlTreatment) {
    throw OpenFeatureException(
      controlValueErrorMessage,
      errorCode: ErrorCode.flagNotFound,
    );
  }
  return ResolutionDetails<String>(
    value: result.treatment,
    variant: result.treatment,
    reason: 'TARGETING_MATCH',
    flagMetadata: {'config': result.config ?? ''},
  );
}
