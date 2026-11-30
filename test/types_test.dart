import 'package:test/test.dart';
import 'package:split_openfeature_provider_dart_client/src/types.dart';

void main() {
  group('controlTreatment constant', () {
    test('has expected value', () {
      expect(controlTreatment, equals('control'));
    });
  });

  group('controlValueErrorMessage constant', () {
    test('has expected value', () {
      expect(
        controlValueErrorMessage,
        equals("Received the 'control' value from Split."),
      );
    });
  });

  group('invalidTrafficTypeMessage constant', () {
    test('has expected value', () {
      expect(
        invalidTrafficTypeMessage,
        equals(
          "EvaluationContext requires a non-empty String 'trafficType' attribute.",
        ),
      );
    });
  });

  group('Consumer', () {
    test('equality - identical fields', () {
      final consumer1 = Consumer(
        targetingKey: 'user-123',
        trafficType: 'user',
        attributes: {'age': 25, 'plan': 'premium'},
      );
      final consumer2 = Consumer(
        targetingKey: 'user-123',
        trafficType: 'user',
        attributes: {'age': 25, 'plan': 'premium'},
      );

      expect(consumer1, equals(consumer2));
      expect(consumer1.hashCode, equals(consumer2.hashCode));
    });

    test('inequality - different targetingKey', () {
      final consumer1 = Consumer(
        targetingKey: 'user-123',
        trafficType: 'user',
        attributes: {'age': 25},
      );
      final consumer2 = Consumer(
        targetingKey: 'user-456',
        trafficType: 'user',
        attributes: {'age': 25},
      );

      expect(consumer1, isNot(equals(consumer2)));
    });

    test('inequality - different trafficType', () {
      final consumer1 = Consumer(
        targetingKey: 'user-123',
        trafficType: 'user',
        attributes: {'age': 25},
      );
      final consumer2 = Consumer(
        targetingKey: 'user-123',
        trafficType: 'account',
        attributes: {'age': 25},
      );

      expect(consumer1, isNot(equals(consumer2)));
    });

    test('inequality - different attributes value', () {
      final consumer1 = Consumer(
        targetingKey: 'user-123',
        trafficType: 'user',
        attributes: {'age': 25, 'plan': 'premium'},
      );
      final consumer2 = Consumer(
        targetingKey: 'user-123',
        trafficType: 'user',
        attributes: {'age': 25, 'plan': 'basic'},
      );

      expect(consumer1, isNot(equals(consumer2)));
    });

    test('inequality - different attributes keys', () {
      final consumer1 = Consumer(
        targetingKey: 'user-123',
        trafficType: 'user',
        attributes: {'age': 25, 'plan': 'premium'},
      );
      final consumer2 = Consumer(
        targetingKey: 'user-123',
        trafficType: 'user',
        attributes: {'age': 25, 'region': 'us-west'},
      );

      expect(consumer1, isNot(equals(consumer2)));
    });

    test('with null targetingKey', () {
      final consumer1 = Consumer(
        targetingKey: null,
        trafficType: 'user',
        attributes: {'age': 25},
      );
      final consumer2 = Consumer(
        targetingKey: null,
        trafficType: 'user',
        attributes: {'age': 25},
      );

      expect(consumer1, equals(consumer2));
      expect(consumer1.hashCode, equals(consumer2.hashCode));
    });

    test('toString contains expected fields', () {
      final consumer = Consumer(
        targetingKey: 'user-123',
        trafficType: 'account',
        attributes: {'age': 25, 'plan': 'premium'},
      );

      final str = consumer.toString();
      expect(str, contains('Consumer('));
      expect(str, contains('user-123'));
      expect(str, contains('account'));
      expect(str, contains('age'));
      expect(str, contains('25'));
      expect(str, contains('plan'));
      expect(str, contains('premium'));
    });
  });

  group('Consumer bucketingKey', () {
    Consumer withBucket(String? bucketingKey) => Consumer(
      targetingKey: 'user-123',
      trafficType: 'user',
      attributes: const {'age': 25},
      bucketingKey: bucketingKey,
    );

    test('defaults to null', () {
      const consumer = Consumer(
        targetingKey: 'u',
        trafficType: null,
        attributes: {},
      );
      expect(consumer.bucketingKey, isNull);
    });

    test('equal when bucketingKey matches', () {
      expect(withBucket('b1'), equals(withBucket('b1')));
      expect(withBucket('b1').hashCode, equals(withBucket('b1').hashCode));
    });

    test('inequality and hash differ when only bucketingKey differs', () {
      expect(withBucket('b1'), isNot(equals(withBucket('b2'))));
      expect(withBucket('b1'), isNot(equals(withBucket(null))));
      expect(withBucket('b1').hashCode, isNot(withBucket('b2').hashCode));
    });

    test('toString includes bucketingKey', () {
      expect(withBucket('b1').toString(), contains('bucketingKey: b1'));
    });
  });
}
