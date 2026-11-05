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
}
