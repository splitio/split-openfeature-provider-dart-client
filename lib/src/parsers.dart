/// Treatment string parsers for type-safe flag resolution.
///
/// This file is NOT exported from the public API barrel.
library;

import 'dart:convert';
import 'package:openfeature_dart_client_sdk/openfeature_dart_client_sdk.dart';

/// Maps a Split string treatment to a bool for boolean flag resolution.
///
/// Case-insensitive: 'on' / 'true' → true; 'off' / 'false' → false.
/// Any other value throws [OpenFeatureException] with [ErrorCode.parseError].
bool parseBooleanTreatment(String treatment) {
  final lower = treatment.toLowerCase();
  if (lower == 'on' || lower == 'true') return true;
  if (lower == 'off' || lower == 'false') return false;
  throw OpenFeatureException(
    'Invalid boolean value for $treatment',
    errorCode: ErrorCode.parseError,
  );
}

/// Parses a Split string treatment as an int.
///
/// - `null` → [OpenFeatureException] with message "Invalid 'undefined' value."
/// - Non-int (including '1.5', 'abc', '') → [OpenFeatureException] with message
///   "Invalid numeric value `<treatment>`".
int parseValidInt(String? treatment) {
  if (treatment == null) {
    throw OpenFeatureException(
      "Invalid 'undefined' value.",
      errorCode: ErrorCode.parseError,
    );
  }
  final result = int.tryParse(treatment);
  if (result == null) {
    throw OpenFeatureException(
      'Invalid numeric value $treatment',
      errorCode: ErrorCode.parseError,
    );
  }
  return result;
}

/// Parses a Split string treatment as a double.
///
/// - `null` → [OpenFeatureException] with message "Invalid 'undefined' value."
/// - Non-numeric or 'NaN' → [OpenFeatureException] with message
///   "Invalid numeric value `<treatment>`".
/// - 'Infinity' and '-Infinity' are accepted (matches JS).
double parseValidDouble(String? treatment) {
  if (treatment == null) {
    throw OpenFeatureException(
      "Invalid 'undefined' value.",
      errorCode: ErrorCode.parseError,
    );
  }
  final result = double.tryParse(treatment);
  if (result == null || result.isNaN) {
    throw OpenFeatureException(
      'Invalid numeric value $treatment',
      errorCode: ErrorCode.parseError,
    );
  }
  return result;
}

/// Parses a Split string treatment as a JSON object.
///
/// - `null` → [OpenFeatureException] with message "Invalid 'undefined' JSON value."
/// - Bad JSON → [OpenFeatureException] with message starting "Error parsing".
/// - JSON that isn't a Map (arrays, scalars, null) → [OpenFeatureException]
///   with message containing 'expected "object"'.
///
/// Returned map is typed [Map]<[String], [Object]?>.
Map<String, Object?> parseValidJsonObject(String? treatment) {
  if (treatment == null) {
    throw OpenFeatureException(
      "Invalid 'undefined' JSON value.",
      errorCode: ErrorCode.parseError,
    );
  }
  final Object? decoded;
  try {
    decoded = jsonDecode(treatment);
  } catch (err) {
    throw OpenFeatureException(
      'Error parsing $treatment as JSON, $err',
      errorCode: ErrorCode.parseError,
    );
  }
  if (decoded is! Map) {
    throw OpenFeatureException(
      'Flag value $treatment had unexpected type ${decoded.runtimeType}, expected "object"',
      errorCode: ErrorCode.parseError,
    );
  }
  return Map<String, Object?>.from(decoded);
}
