import 'package:test/test.dart';
import 'package:split_openfeature_provider_dart_client/src/types.dart';
import 'package:split_openfeature_provider_dart_client/src/evaluation.dart';
import 'package:openfeature_dart_client_sdk/openfeature_dart_client_sdk.dart';
import 'package:splitio_client_side/splitio_client_side.dart'
    hide Matcher; // Avoid collision with package:test Matcher
import 'support/fake_split_client.dart';

void main() {
  group('evaluateTreatment', () {
    late FakeSplitClient fake;

    setUp(() {
      fake = FakeSplitClient();
    });

    test('happy path - default config', () {
      fake.setTreatment(const EvaluationResult(treatment: 'on'));

      final result = evaluateTreatment(fake, 'feature_a', _consumer());

      expect(result.value, equals('on'));
      expect(result.variant, equals('on'));
      expect(result.reason, equals('TARGETING_MATCH'));
      expect(result.flagMetadata['config'], equals(''));
      expect(result.errorCode, isNull);
    });

    test('config passthrough (raw string, not parsed)', () {
      fake.setTreatment(
          const EvaluationResult(treatment: 'v_a', config: '{"foo":1}'));

      final result = evaluateTreatment(fake, 'feature_a', _consumer());

      expect(result.flagMetadata['config'], equals('{"foo":1}'));
      expect(result.value, equals('v_a'));
      expect(result.variant, equals('v_a'));
    });

    test('control treatment throws flagNotFound', () {
      fake.setTreatment(const EvaluationResult(treatment: 'control'));

      expect(
        () => evaluateTreatment(fake, 'feature_a', _consumer()),
        _isFlagNotFound(controlValueErrorMessage),
      );
    });

    test('control with config still throws', () {
      fake.setTreatment(
          const EvaluationResult(treatment: 'control', config: '{"foo":1}'));

      expect(
        () => evaluateTreatment(fake, 'feature_a', _consumer()),
        _isFlagNotFound(controlValueErrorMessage),
      );
    });

    test('empty flagKey throws flagNotFound and does NOT call Split', () {
      fake.setTreatment(const EvaluationResult(treatment: 'on'));

      expect(
        () => evaluateTreatment(fake, '', _consumer()),
        _isFlagNotFound('flagKey must be a non-empty string'),
      );
      expect(fake.calls, isEmpty);
    });

    test('consumer attributes forwarded to Split', () {
      fake.setTreatment(const EvaluationResult(treatment: 'on'));

      evaluateTreatment(
          fake, 'feature_a', _consumer(attributes: {'plan': 'pro', 'age': 30}));

      expect(fake.calls.length, equals(1));
      expect(fake.calls.single.flag, equals('feature_a'));
      expect(fake.calls.single.attributes, equals({'plan': 'pro', 'age': 30}));
    });

    test('empty attributes forwarded as empty map, not null', () {
      fake.setTreatment(const EvaluationResult(treatment: 'on'));

      evaluateTreatment(fake, 'feature_a', _consumer());

      expect(fake.calls.single.attributes, isNotNull);
      expect(fake.calls.single.attributes, isEmpty);
    });
  });
}

Matcher _isFlagNotFound(String expectedMessage) => throwsA(
      isA<OpenFeatureException>()
          .having((e) => e.errorCode, 'errorCode', ErrorCode.flagNotFound)
          .having((e) => e.message, 'message', expectedMessage),
    );

Consumer _consumer({
  String? targetingKey,
  String trafficType = 'user',
  Map<String, Object?> attributes = const {},
}) =>
    Consumer(
      targetingKey: targetingKey,
      trafficType: trafficType,
      attributes: attributes,
    );
