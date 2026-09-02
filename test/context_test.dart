import 'package:test/test.dart';
import 'package:split_openfeature_provider_dart_client/src/types.dart';
import 'package:split_openfeature_provider_dart_client/src/context.dart';
import 'package:openfeature_dart_client_sdk/openfeature_dart_client_sdk.dart';

void main() {
  group('transformContext', () {
    test('happy path - trafficType present', () {
      final context = EvaluationContext(
        targetingKey: 'u1',
        attributes: {
          'trafficType': 'account',
          'plan': 'pro',
        },
      );

      final consumer = transformContext(context);

      expect(consumer.targetingKey, equals('u1'));
      expect(consumer.trafficType, equals('account'));
      expect(consumer.attributes, equals({'plan': 'pro'}));
    });

    test('targetingKey is null', () {
      final context = EvaluationContext(
        attributes: {
          'trafficType': 'user',
          'age': 30,
        },
      );

      final consumer = transformContext(context);

      expect(consumer.targetingKey, isNull);
      expect(consumer.trafficType, equals('user'));
      expect(consumer.attributes, equals({'age': 30}));
    });

    test('attributes preserved except trafficType', () {
      final context = EvaluationContext(
        targetingKey: 'u1',
        attributes: {
          'trafficType': 'account',
          'a': 1,
          'b': 'x',
          'c': true,
        },
      );

      final consumer = transformContext(context);

      expect(consumer.attributes.containsKey('a'), isTrue);
      expect(consumer.attributes['a'], equals(1));
      expect(consumer.attributes.containsKey('b'), isTrue);
      expect(consumer.attributes['b'], equals('x'));
      expect(consumer.attributes.containsKey('c'), isTrue);
      expect(consumer.attributes['c'], equals(true));
      expect(consumer.attributes.containsKey('trafficType'), isFalse);
    });

    test('trafficType is not trimmed on the way through', () {
      final context = EvaluationContext(
        attributes: {
          'trafficType': '  account  ',
        },
      );

      final consumer = transformContext(context);

      expect(consumer.trafficType, equals('  account  '));
    });

    test('empty attributes-after-strip', () {
      final context = EvaluationContext(
        attributes: {
          'trafficType': 'user',
        },
      );

      final consumer = transformContext(context);

      expect(consumer.attributes.isEmpty, isTrue);
    });

    test('returned attributes map is a fresh instance', () {
      final context = EvaluationContext(
        attributes: {
          'trafficType': 'user',
          'foo': 'bar',
        },
      );

      final consumer = transformContext(context);

      expect(identical(consumer.attributes, context.attributes), isFalse);
    });

    test('missing trafficType throws', () {
      final context = EvaluationContext(
        attributes: {
          'foo': 'bar',
        },
      );

      expect(
        () => transformContext(context),
        throwsA(
          isA<OpenFeatureException>()
              .having((e) => e.errorCode, 'errorCode', ErrorCode.invalidContext)
              .having((e) => e.message, 'message', invalidTrafficTypeMessage),
        ),
      );
    });

    test('trafficType is a non-String throws', () {
      final context = EvaluationContext(
        attributes: {
          'trafficType': 42,
        },
      );

      expect(
        () => transformContext(context),
        throwsA(
          isA<OpenFeatureException>()
              .having((e) => e.errorCode, 'errorCode', ErrorCode.invalidContext)
              .having((e) => e.message, 'message', invalidTrafficTypeMessage),
        ),
      );
    });

    test('trafficType is an empty string throws', () {
      final context = EvaluationContext(
        attributes: {
          'trafficType': '',
        },
      );

      expect(
        () => transformContext(context),
        throwsA(
          isA<OpenFeatureException>()
              .having((e) => e.errorCode, 'errorCode', ErrorCode.invalidContext)
              .having((e) => e.message, 'message', invalidTrafficTypeMessage),
        ),
      );
    });

    test('trafficType is whitespace-only throws', () {
      final context = EvaluationContext(
        attributes: {
          'trafficType': '   ',
        },
      );

      expect(
        () => transformContext(context),
        throwsA(
          isA<OpenFeatureException>()
              .having((e) => e.errorCode, 'errorCode', ErrorCode.invalidContext)
              .having((e) => e.message, 'message', invalidTrafficTypeMessage),
        ),
      );
    });

    test('trafficType explicitly null throws', () {
      final context = EvaluationContext(
        attributes: {
          'trafficType': null,
        },
      );

      expect(
        () => transformContext(context),
        throwsA(
          isA<OpenFeatureException>()
              .having((e) => e.errorCode, 'errorCode', ErrorCode.invalidContext)
              .having((e) => e.message, 'message', invalidTrafficTypeMessage),
        ),
      );
    });
  });
}
