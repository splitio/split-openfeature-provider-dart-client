import 'package:openfeature_dart_client_sdk/openfeature_dart_client_sdk.dart';
import 'package:split_openfeature_provider_dart_client/src/split_key.dart';
import 'package:split_openfeature_provider_dart_client/src/types.dart';
import 'package:splitio_client_side/splitio_client_side.dart' show Key;
import 'package:test/test.dart';

EvaluationContext _ctx(String? targetingKey, [Object? bucketingKey]) =>
    EvaluationContext(
      targetingKey: targetingKey,
      attributes: {'bucketingKey': bucketingKey},
    );

Consumer _consumer(String? targetingKey, [String? bucketingKey]) => Consumer(
  targetingKey: targetingKey,
  trafficType: null,
  attributes: const {},
  bucketingKey: bucketingKey,
);

void main() {
  group('readBucketingKey', () {
    test('absent / null → no value, no reason', () {
      expect(readBucketingKey(null), (value: null, reason: null));
    });

    test('non-blank String → trimmed value', () {
      expect(readBucketingKey('b1'), (value: 'b1', reason: null));
      expect(readBucketingKey(' b1 '), (value: 'b1', reason: null));
    });

    test('blank → reason "it is blank"', () {
      expect(readBucketingKey(''), (value: null, reason: 'it is blank'));
      expect(readBucketingKey(' \t '), (value: null, reason: 'it is blank'));
    });

    test('non-String → reason "it is not a string"', () {
      for (final v in <Object>[7, 1.5, true, <String>[], <String, int>{}]) {
        expect(readBucketingKey(v), (
          value: null,
          reason: 'it is not a string',
        ), reason: '$v');
      }
    });

    test('no length check (left to the SDK)', () {
      final long = 'b' * 251;
      expect(readBucketingKey(long), (value: long, reason: null));
    });
  });

  group('bucketingKeyWarning', () {
    test('null when valid with a targeting key, or absent', () {
      expect(bucketingKeyWarning(_ctx('u1', 'b1')), isNull);
      expect(bucketingKeyWarning(_ctx('u1')), isNull);
      expect(bucketingKeyWarning(_ctx(null)), isNull);
      expect(
        bucketingKeyWarning(EvaluationContext(targetingKey: 'u1')),
        isNull,
      );
    });

    test(
      'invalid value names bucketingKey and the reason, never the value',
      () {
        expect(
          bucketingKeyWarning(_ctx('u1', '   ')),
          'bucketingKey ignored because it is blank; '
          'using the targeting key only.',
        );
        expect(
          bucketingKeyWarning(_ctx('u1', 4242)),
          'bucketingKey ignored because it is not a string; '
          'using the targeting key only.',
        );
        expect(bucketingKeyWarning(_ctx('u1', 4242)), isNot(contains('4242')));
      },
    );

    test('valid value without a targeting key ("" counts as missing)', () {
      const expected =
          'bucketingKey ignored because the context has no targetingKey.';
      expect(bucketingKeyWarning(_ctx(null, 'secret-b')), expected);
      expect(bucketingKeyWarning(_ctx('', 'secret-b')), expected);
    });

    test('invalid value without a targeting key', () {
      expect(
        bucketingKeyWarning(_ctx(null, '')),
        'bucketingKey ignored because it is blank.',
      );
    });
  });

  group('toSplitKey', () {
    test('targeting key + bucketing key → composite Key', () {
      expect(
        toSplitKey(_consumer('u1', 'b1')),
        const Key(matchingKey: 'u1', bucketingKey: 'b1'),
      );
    });

    test('targeting key only → Key without bucketing key', () {
      final key = toSplitKey(_consumer('u1'));
      expect(key, const Key(matchingKey: 'u1'));
      expect(key!.bucketingKey, isNull);
    });

    test('missing or empty targeting key → null', () {
      expect(toSplitKey(_consumer(null, 'b1')), isNull);
      expect(toSplitKey(_consumer('', 'b1')), isNull);
    });

    test('keys compare by matching and bucketing key', () {
      expect(
        toSplitKey(_consumer('u1', 'b1')),
        toSplitKey(_consumer('u1', 'b1')),
      );
      expect(
        toSplitKey(_consumer('u1', 'b1')),
        isNot(toSplitKey(_consumer('u1', 'b2'))),
      );
      expect(
        toSplitKey(_consumer('u1', 'b1')),
        isNot(toSplitKey(_consumer('u1'))),
      );
    });
  });
}
