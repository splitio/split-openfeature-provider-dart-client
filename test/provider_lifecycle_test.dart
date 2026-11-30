import 'dart:async';

import 'package:openfeature_dart_client_sdk/openfeature_dart_client_sdk.dart';
import 'package:openfeature_dart_client_sdk/openfeature_dart_client_sdk_experimental.dart'
    show createIsolatedOpenFeatureAPI;
import 'package:split_openfeature_provider_dart_client/split_openfeature_provider_dart_client.dart';
import 'package:splitio_client_side/splitio_client_side.dart' hide Matcher;
import 'package:test/test.dart';

import 'support/fake_split_factory.dart';

Future<void> pump() async {
  for (var i = 0; i < 4; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

EvaluationContext ctx([String? key]) =>
    EvaluationContext(targetingKey: key, attributes: {'trafficType': 'user'});

void main() {
  late FakeSplitFactory factory;
  late OpenFeatureSplitProvider provider;
  late List<ProviderEvent> events;
  late StreamSubscription<ProviderEvent> sub;

  setUp(() {
    factory = FakeSplitFactory();
    provider = OpenFeatureSplitProvider(factory);
    events = [];
    sub = provider.events.listen(events.add);
  });

  tearDown(() async {
    await sub.cancel();
  });

  List<ProviderEventType> types() => events.map((e) => e.type).toList();

  group('R1 initialize uses the initial context', () {
    test('non-empty targetingKey binds the client for that key', () async {
      final f = provider.initialize(ctx('qa_on_user'));
      await pump();
      factory.clientsByKey['qa_on_user']!.simulateReady();
      await f;
      factory.clientsByKey['qa_on_user']!.setTreatment(
        const EvaluationResult(treatment: 'on'),
      );

      final r = provider.resolveBooleanValue('f', false, ctx('qa_on_user'));

      expect(r.value, isTrue);
      expect(factory.clientsByKey['qa_on_user']!.calls, hasLength(1));
      expect(factory.defaultClient.calls, isEmpty);
    });

    test('no targetingKey keeps the factory default client', () async {
      final f = provider.initialize(ctx());
      await pump();
      factory.defaultClient.simulateReady();
      await f;
      expect(factory.clientsByKey.keys, ['__default__']);
    });

    test('empty targetingKey keeps the factory default client', () async {
      final f = provider.initialize(ctx(''));
      await pump();
      factory.defaultClient.simulateReady();
      await f;
      expect(factory.clientsByKey.keys, ['__default__']);
    });
  });

  group('R2 reconciling', () {
    test('key change emits exactly reconciling then contextChanged', () async {
      final f = provider.onContextChanged(ctx('a'), ctx('b'));
      await pump();
      factory.clientsByKey['b']!.simulateReady();
      await f;
      await pump();
      expect(types(), [
        ProviderEventType.reconciling,
        ProviderEventType.contextChanged,
      ]);
    });

    test('same-key change emits a single contextChanged', () async {
      await provider.onContextChanged(ctx('a'), ctx('a'));
      await pump();
      expect(types(), [ProviderEventType.contextChanged]);
    });
  });

  group('R3 recovery', () {
    test('initialize timeout then late ready emits error then ready', () async {
      final f = provider.initialize(ctx());
      final expectation = expectLater(f, throwsA(isA<OpenFeatureException>()));
      await pump();
      factory.defaultClient.simulateTimeout();
      await expectation;
      factory.defaultClient.simulateReady();
      await pump();
      expect(types(), [ProviderEventType.error, ProviderEventType.ready]);
    });

    test(
      'context-change timeout keeps new client; late ready emits ready only',
      () async {
        final f = provider.onContextChanged(ctx('a'), ctx('b'));
        final expectation = expectLater(
          f,
          throwsA(isA<OpenFeatureException>()),
        );
        await pump();
        final b = factory.clientsByKey['b']!;
        b.simulateTimeout();
        await expectation;
        await pump();
        expect(types(), [
          ProviderEventType.reconciling,
          ProviderEventType.error,
        ]);
        expect(events.last.errorCode, ErrorCode.general);

        b.simulateReady();
        await pump();
        expect(types(), [
          ProviderEventType.reconciling,
          ProviderEventType.error,
          ProviderEventType.ready,
        ]);

        // Evaluations use key b; its update subscription is still attached.
        b.setTreatment(const EvaluationResult(treatment: 'on'));
        provider.resolveStringValue('f', '', ctx('b'));
        expect(b.calls, hasLength(1));
        b.simulateUpdate(['x']);
        await pump();
        expect(events.last.type, ProviderEventType.configurationChanged);
      },
    );

    test('retry after timeout emits reconciling then contextChanged', () async {
      final f = provider.onContextChanged(ctx('a'), ctx('b'));
      final expectation = expectLater(f, throwsA(isA<OpenFeatureException>()));
      await pump();
      final b = factory.clientsByKey['b']!;
      b.simulateTimeout();
      await expectation;
      b.simulateReady();
      await pump();
      events.clear();

      await provider.onContextChanged(ctx('a'), ctx('b'));
      await pump();
      expect(types(), [
        ProviderEventType.reconciling,
        ProviderEventType.contextChanged,
      ]);
    });

    test('superseded client late events are dropped', () async {
      final f = provider.onContextChanged(ctx('a'), ctx('b'));
      final expectation = expectLater(f, throwsA(isA<OpenFeatureException>()));
      await pump();
      factory.clientsByKey['b']!.simulateTimeout();
      await expectation;

      final f2 = provider.onContextChanged(ctx('b'), ctx('c'));
      await pump();
      factory.clientsByKey['c']!.simulateReady();
      await f2;
      await pump();
      events.clear();

      factory.clientsByKey['b']!.simulateReady();
      await pump();
      expect(events, isEmpty);
    });

    test('superseded initial client updates/ready are dropped', () async {
      final f = provider.initialize(ctx());
      final expectation = expectLater(f, throwsA(isA<OpenFeatureException>()));
      await pump();
      factory.defaultClient.simulateTimeout();
      await expectation;
      final f2 = provider.onContextChanged(ctx(), ctx('b'));
      await pump();
      factory.clientsByKey['b']!.simulateReady();
      await f2;
      await pump();
      events.clear();
      factory.defaultClient.simulateReady();
      await pump();
      expect(events, isEmpty);
    });

    test('ready after shutdown does not throw', () async {
      final f = provider.initialize(ctx());
      // SHUT-03: shutdown rejects the pending initialize at once.
      final expectation = expectLater(f, throwsA(isA<OpenFeatureException>()));
      await pump();
      await provider.shutdown();
      factory.defaultClient.simulateReady();
      await pump();
      factory.defaultClient.simulateTimeout();
      await pump();
      await expectation;
    });

    test('timeout after shutdown does not throw', () async {
      final f = provider.initialize(ctx());
      final expectation = expectLater(f, throwsA(isA<OpenFeatureException>()));
      await pump();
      await provider.shutdown();
      factory.defaultClient.simulateTimeout();
      await pump();
      await expectation;
    });
  });

  group('SHUT-03 shutdown while waiting', () {
    test('rejects a pending initialize and emits error', () async {
      final f = provider.initialize(ctx());
      final expectation = expectLater(
        f,
        throwsA(
          isA<OpenFeatureException>().having(
            (e) => e.message,
            'message',
            'Provider has been shut down',
          ),
        ),
      );
      await pump();
      await provider.shutdown();
      await expectation;
      expect(types(), [ProviderEventType.error]);
    });

    test('rejects a pending key change', () async {
      final f = provider.initialize(ctx());
      await pump();
      factory.defaultClient.simulateReady();
      await f;
      final change = provider.onContextChanged(ctx(), ctx('b'));
      final expectation = expectLater(
        change,
        throwsA(isA<OpenFeatureException>()),
      );
      await pump();
      await provider.shutdown();
      await expectation;
      factory.clientsByKey['b']!.simulateReady();
      await pump();
      expect(types().last, ProviderEventType.error);
    });

    test('setProviderAndWait settles within 1 s on shutdown', () async {
      final api = createIsolatedOpenFeatureAPI();
      final wait = api.setProviderAndWait(provider);
      await pump();
      final sw = Stopwatch()..start();
      await provider.shutdown();
      await expectLater(wait, throwsA(anything));
      expect(sw.elapsed, lessThan(const Duration(seconds: 1)));
    });

    test('shutdown after ready emits nothing extra', () async {
      final f = provider.initialize(ctx());
      await pump();
      factory.defaultClient.simulateReady();
      await f;
      await pump();
      events.clear();
      await provider.shutdown();
      expect(events, isEmpty);
    });
  });

  group('R8 evaluation after shutdown', () {
    test('returns providerNotReady, not flagNotFound', () async {
      final f = provider.initialize(ctx());
      await pump();
      factory.defaultClient.simulateReady();
      await f;
      await provider.shutdown();

      expect(
        () => provider.resolveBooleanValue('f', false, ctx()),
        throwsA(
          isA<OpenFeatureException>().having(
            (e) => e.errorCode,
            'errorCode',
            ErrorCode.providerNotReady,
          ),
        ),
      );
    });
  });

  group('bucketingKey (C8)', () {
    late List<String> logs;
    setUp(() => logs = []);

    // Runs [body] capturing provider prints (the bucketingKey warnings).
    R capture<R>(R Function() body) => runZoned(
      body,
      zoneSpecification: ZoneSpecification(
        print: (self, parent, zone, line) => logs.add(line),
      ),
    );

    EvaluationContext bctx(String? key, Object? bucketingKey, [Map? more]) =>
        EvaluationContext(
          targetingKey: key,
          attributes: {
            'trafficType': 'user',
            'bucketingKey': bucketingKey,
            ...?more?.cast<String, Object?>(),
          },
        );

    Future<void> init(EvaluationContext context, String clientId) async {
      final f = capture(() => provider.initialize(context));
      await pump();
      factory.clientsByKey[clientId]!.simulateReady();
      await f;
    }

    Future<void> change(
      EvaluationContext from,
      EvaluationContext to, [
      String? clientId,
    ]) async {
      final f = capture(() => provider.onContextChanged(from, to));
      await pump();
      if (clientId != null) factory.clientsByKey[clientId]!.simulateReady();
      await f;
      await pump();
    }

    Matcher warningFor(String reason) => allOf(
      contains('[split_openfeature_provider]'),
      contains('bucketingKey'),
      contains(reason),
    );

    group('initialize binds the initial context key', () {
      test('C8-1 targeting + bucketing key → Key(u1, b1) client', () async {
        await init(bctx('u1', 'b1'), 'u1#b1');

        expect(
          factory.requestedKeys.last,
          const Key(matchingKey: 'u1', bucketingKey: 'b1'),
        );
        final bound = factory.clientsByKey['u1#b1']!;
        bound.setTreatment(const EvaluationResult(treatment: 'on'));
        expect(
          provider.resolveBooleanValue('f', false, bctx('u1', 'b1')).value,
          isTrue,
        );
        expect(bound.calls, hasLength(1));
        expect(factory.defaultClient.calls, isEmpty);
        expect(logs, isEmpty);
      });

      test('C8-2 absent / null → Key(u1) with no bucketing key', () async {
        await init(ctx('u1'), 'u1');
        await init(bctx('u1', null), 'u1');

        expect(factory.requestedKeys.skip(1), [
          const Key(matchingKey: 'u1'),
          const Key(matchingKey: 'u1'),
        ]);
        expect(factory.clientsByKey.keys, ['__default__', 'u1']);
        expect(logs, isEmpty);
      });

      for (final (value, reason) in <(Object, String)>[
        ('', 'it is blank'),
        ('   ', 'it is blank'),
        (4242, 'it is not a string'),
      ]) {
        test('C8-3 invalid "$value" → targeting key only + warning', () async {
          await init(bctx('u1', value), 'u1');

          expect(factory.requestedKeys.last, const Key(matchingKey: 'u1'));
          expect(logs, [warningFor(reason)]);
          expect(logs.single, contains('using the targeting key only'));
          if (value is int) expect(logs.single, isNot(contains('$value')));
          expect(types(), [ProviderEventType.ready]);
        });
      }

      test('C8-4c padded " b1 " → Key(u1, b1)', () async {
        await init(bctx('u1', ' b1 '), 'u1#b1');

        expect(
          factory.requestedKeys.last,
          const Key(matchingKey: 'u1', bucketingKey: 'b1'),
        );
      });

      for (final key in <String?>[null, '']) {
        test('C8-5 / 4d targetingKey "$key" + bucketingKey → default client '
            '+ warning', () async {
          await init(bctx(key, 'secret-b'), '__default__');

          expect(factory.requestedKeys, [null]);
          expect(factory.clientsByKey.keys, ['__default__']);
          expect(logs, [warningFor('no targetingKey')]);
          expect(logs.single, isNot(contains('secret-b')));
        });
      }
    });

    group('evaluation', () {
      test('C8-4 bucketingKey never forwarded as an attribute', () async {
        await init(bctx('u1', 'b1'), 'u1#b1');
        final bound = factory.clientsByKey['u1#b1']!;
        bound.setTreatment(const EvaluationResult(treatment: 'on'));

        for (final v in <Object?>['b1', '   ', 7, null]) {
          provider.resolveStringValue('f', '', bctx('u1', v, {'plan': 'pro'}));
          expect(bound.calls.last.attributes, {'plan': 'pro'}, reason: '$v');
        }
      });

      test('other spellings are forwarded and do not change the key', () async {
        final c = EvaluationContext(
          targetingKey: 'u1',
          attributes: {'BucketingKey': 'x', 'bucketing_key': 'y'},
        );
        await init(c, 'u1');
        final bound = factory.clientsByKey['u1']!;
        bound.setTreatment(const EvaluationResult(treatment: 'on'));

        provider.resolveStringValue('f', '', c);

        expect(factory.requestedKeys.last, const Key(matchingKey: 'u1'));
        expect(bound.calls.last.attributes, {
          'BucketingKey': 'x',
          'bucketing_key': 'y',
        });
      });

      test('C8-4b over-length is passed through; control → flagNotFound, no '
          'provider warning', () async {
        final long = 'b' * 251;
        await init(bctx('u1', long), 'u1#$long');

        expect(
          factory.requestedKeys.last,
          Key(matchingKey: 'u1', bucketingKey: long),
        );
        expect(logs, isEmpty);
        // The SDK rejects the key and hands out a client returning control.
        expect(
          () => provider.resolveBooleanValue('f', false, bctx('u1', long)),
          throwsA(
            isA<OpenFeatureException>().having(
              (e) => e.errorCode,
              'errorCode',
              ErrorCode.flagNotFound,
            ),
          ),
        );
      });
    });

    group('C8-7 onContextChanged compares the effective Split key', () {
      setUp(() async {
        await init(bctx('u1', 'b1'), 'u1#b1');
        events.clear();
        logs.clear();
      });

      test('bucketingKey-only change → new client, reconciling then '
          'contextChanged', () async {
        await change(bctx('u1', 'b1'), bctx('u1', 'b2'), 'u1#b2');

        expect(
          factory.requestedKeys.last,
          const Key(matchingKey: 'u1', bucketingKey: 'b2'),
        );
        expect(types(), [
          ProviderEventType.reconciling,
          ProviderEventType.contextChanged,
        ]);
        final b2 = factory.clientsByKey['u1#b2']!;
        b2.setTreatment(const EvaluationResult(treatment: 'on'));
        provider.resolveStringValue('f', '', bctx('u1', 'b2'));
        expect(b2.calls, hasLength(1));
        expect(factory.clientsByKey['u1#b1']!.calls, isEmpty);
      });

      test('targeting key change keeps the bucketing key', () async {
        await change(bctx('u1', 'b1'), bctx('u2', 'b1'), 'u2#b1');

        expect(
          factory.requestedKeys.last,
          const Key(matchingKey: 'u2', bucketingKey: 'b1'),
        );
        expect(types(), [
          ProviderEventType.reconciling,
          ProviderEventType.contextChanged,
        ]);
      });

      test('unchanged keys, new attributes → no-op contextChanged', () async {
        final requested = factory.requestedKeys.length;
        await change(bctx('u1', 'b1'), bctx('u1', ' b1 ', {'plan': 'pro'}));

        expect(factory.requestedKeys, hasLength(requested));
        expect(types(), [ProviderEventType.contextChanged]);
        final bound = factory.clientsByKey['u1#b1']!;
        bound.setTreatment(const EvaluationResult(treatment: 'on'));
        provider.resolveStringValue('f', '', bctx('u1', 'b1', {'plan': 'pro'}));
        expect(bound.calls.last.attributes, {'plan': 'pro'});
      });

      test('valid → invalid = removing it: Key(u1) client + warning', () async {
        await change(bctx('u1', 'b1'), bctx('u1', '   '), 'u1');

        expect(factory.requestedKeys.last, const Key(matchingKey: 'u1'));
        expect(types(), [
          ProviderEventType.reconciling,
          ProviderEventType.contextChanged,
        ]);
        expect(logs, [warningFor('it is blank')]);
      });

      test(
        'valid → absent = removing it: Key(u1) client, no warning',
        () async {
          await change(bctx('u1', 'b1'), ctx('u1'), 'u1');

          expect(factory.requestedKeys.last, const Key(matchingKey: 'u1'));
          expect(logs, isEmpty);
        },
      );

      for (final key in <String?>[null, '']) {
        test(
          'C8-5 / 4d targetingKey "$key" keeps the bound client + warning',
          () async {
            final requested = factory.requestedKeys.length;
            await change(bctx('u1', 'b1'), bctx(key, 'b2'));

            expect(factory.requestedKeys, hasLength(requested));
            expect(types(), [ProviderEventType.contextChanged]);
            expect(logs, [warningFor('no targetingKey')]);
            final bound = factory.clientsByKey['u1#b1']!;
            bound.setTreatment(const EvaluationResult(treatment: 'on'));
            provider.resolveStringValue('f', '', bctx(key, 'b2'));
            expect(bound.calls, hasLength(1));
          },
        );
      }

      test('C8-4b over-length change is passed through to the SDK', () async {
        final long = 'b' * 251;
        await change(bctx('u1', 'b1'), bctx('u1', long), 'u1#$long');

        expect(
          factory.requestedKeys.last,
          Key(matchingKey: 'u1', bucketingKey: long),
        );
        expect(logs, isEmpty);
      });
    });
  });
}
