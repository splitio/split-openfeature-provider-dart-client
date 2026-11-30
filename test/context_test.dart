import 'dart:async';

import 'package:test/test.dart';
import 'package:split_openfeature_provider_dart_client/src/context.dart';
import 'package:split_openfeature_provider_dart_client/src/types.dart';
import 'package:openfeature_dart_client_sdk/openfeature_dart_client_sdk.dart';

void main() {
  group('transformContext', () {
    test('happy path - trafficType present', () {
      final context = EvaluationContext(
        targetingKey: 'u1',
        attributes: {'trafficType': 'account', 'plan': 'pro'},
      );

      final consumer = transformContext(context);

      expect(consumer.targetingKey, equals('u1'));
      expect(consumer.trafficType, equals('account'));
      expect(consumer.attributes, equals({'plan': 'pro'}));
    });

    test('targetingKey is null', () {
      final context = EvaluationContext(
        attributes: {'trafficType': 'user', 'age': 30},
      );

      final consumer = transformContext(context);

      expect(consumer.targetingKey, isNull);
      expect(consumer.trafficType, equals('user'));
      expect(consumer.attributes, equals({'age': 30}));
    });

    test('attributes preserved except trafficType', () {
      final context = EvaluationContext(
        targetingKey: 'u1',
        attributes: {'trafficType': 'account', 'a': 1, 'b': 'x', 'c': true},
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
        attributes: {'trafficType': '  account  '},
      );

      final consumer = transformContext(context);

      expect(consumer.trafficType, equals('  account  '));
    });

    test('empty attributes-after-strip', () {
      final context = EvaluationContext(attributes: {'trafficType': 'user'});

      final consumer = transformContext(context);

      expect(consumer.attributes.isEmpty, isTrue);
    });

    test('returned attributes map is a fresh instance', () {
      final context = EvaluationContext(
        attributes: {'trafficType': 'user', 'foo': 'bar'},
      );

      final consumer = transformContext(context);

      expect(identical(consumer.attributes, context.attributes), isFalse);
    });

    test('missing trafficType returns null trafficType', () {
      final context = EvaluationContext(attributes: {'foo': 'bar'});

      final consumer = transformContext(context);

      expect(consumer.trafficType, isNull);
      expect(consumer.attributes, equals({'foo': 'bar'}));
    });

    test('trafficType a non-String is stripped, not thrown', () {
      final context = EvaluationContext(
        attributes: {'trafficType': 42, 'plan': 'pro'},
      );

      final consumer = transformContext(context);

      expect(consumer.trafficType, isNull);
      expect(consumer.attributes, equals({'plan': 'pro'}));
    });

    test('trafficType an empty string is stripped, not thrown', () {
      final context = EvaluationContext(
        attributes: {'trafficType': '', 'plan': 'pro'},
      );

      final consumer = transformContext(context);

      expect(consumer.trafficType, isNull);
      expect(consumer.attributes, equals({'plan': 'pro'}));
    });

    test('trafficType whitespace-only is stripped, not thrown', () {
      final context = EvaluationContext(
        attributes: {'trafficType': '   ', 'plan': 'pro'},
      );

      final consumer = transformContext(context);

      expect(consumer.trafficType, isNull);
      expect(consumer.attributes, equals({'plan': 'pro'}));
    });

    test('trafficType explicitly null returns null trafficType', () {
      final context = EvaluationContext(attributes: {'trafficType': null});

      final consumer = transformContext(context);

      expect(consumer.trafficType, isNull);
      expect(consumer.attributes.isEmpty, isTrue);
    });
  });

  group('transformContext bucketingKey (reserved)', () {
    Consumer consumerFor(Object? bucketingKey) => transformContext(
      EvaluationContext(
        targetingKey: 'u1',
        attributes: {'bucketingKey': bucketingKey, 'plan': 'pro'},
      ),
    );

    test('valid value is kept and removed from attributes', () {
      final consumer = consumerFor('b1');

      expect(consumer.bucketingKey, equals('b1'));
      expect(consumer.attributes, equals({'plan': 'pro'}));
    });

    test('padded value is trimmed', () {
      expect(consumerFor(' b1 ').bucketingKey, equals('b1'));
    });

    test('absent value yields null', () {
      final consumer = transformContext(
        EvaluationContext(targetingKey: 'u1', attributes: {'plan': 'pro'}),
      );

      expect(consumer.bucketingKey, isNull);
      expect(consumer.attributes, equals({'plan': 'pro'}));
    });

    for (final invalid in <Object?>[null, '', '   ', 7, true, <String>[]]) {
      test('${invalid.runtimeType} "$invalid" yields null, still removed', () {
        final consumer = consumerFor(invalid);

        expect(consumer.bucketingKey, isNull);
        expect(consumer.attributes, equals({'plan': 'pro'}));
      });
    }

    test('over-length value is passed through (length left to the SDK)', () {
      final long = 'b' * 251;

      expect(consumerFor(long).bucketingKey, equals(long));
    });

    test('trafficType and bucketingKey both removed, others kept', () {
      final consumer = transformContext(
        EvaluationContext(
          targetingKey: 'u1',
          attributes: {'trafficType': 'user', 'bucketingKey': 'b1', 'a': 1},
        ),
      );

      expect(consumer.trafficType, equals('user'));
      expect(consumer.bucketingKey, equals('b1'));
      expect(consumer.attributes, equals({'a': 1}));
    });

    test('other spellings are plain attributes', () {
      final consumer = transformContext(
        EvaluationContext(
          targetingKey: 'u1',
          attributes: {'BucketingKey': 'x', 'bucketing_key': 'y'},
        ),
      );

      expect(consumer.bucketingKey, isNull);
      expect(
        consumer.attributes,
        equals({'BucketingKey': 'x', 'bucketing_key': 'y'}),
      );
    });

    test('does not log', () {
      final logs = <String>[];
      runZoned(
        () => consumerFor('   '),
        zoneSpecification: ZoneSpecification(
          print: (self, parent, zone, line) => logs.add(line),
        ),
      );

      expect(logs, isEmpty);
    });
  });
}
