import 'dart:async';

import 'package:test/test.dart';
import 'package:split_openfeature_provider_dart_client/split_openfeature_provider_dart_client.dart';
import 'package:split_openfeature_provider_dart_client/src/types.dart';
import 'package:openfeature_dart_client_sdk/openfeature_dart_client_sdk.dart';
import 'package:splitio_client_side/splitio_client_side.dart'
    hide Matcher; // Avoid collision with package:test
import 'support/fake_split_factory.dart';

void main() {
  late FakeSplitFactory factory;
  late OpenFeatureSplitProvider provider;

  setUp(() {
    factory = FakeSplitFactory();
    provider = OpenFeatureSplitProvider(factory);
  });

  group('metadata & events', () {
    test('metadata name is "split"', () {
      expect(provider.metadata.name, equals('split'));
    });

    test('events stream is broadcast', () {
      expect(provider.events.isBroadcast, isTrue);
    });
  });

  group('ProviderHooks conformance (spec §2.3.1)', () {
    test('provider exposes a hooks getter returning an empty list', () {
      expect(provider, isA<ProviderHooks>());
      expect((provider as ProviderHooks).hooks, isEmpty);
    });
  });

  group('initialize', () {
    test('completes when client becomes ready and emits ready event', () async {
      final events = <ProviderEvent>[];
      final sub = provider.events.listen(events.add);

      final initFuture = provider.initialize(EvaluationContext.empty);
      await _pumpMicrotasks();
      factory.defaultClient.simulateReady();
      await initFuture;

      expect(events.length, equals(1));
      expect(events[0].type, equals(ProviderEventType.ready));

      await sub.cancel();
    });

    test('errors when client times out', () async {
      final initFuture = provider.initialize(EvaluationContext.empty);
      await _pumpMicrotasks();
      factory.defaultClient.simulateTimeout();

      await expectLater(
        initFuture,
        throwsA(
          isA<OpenFeatureException>()
              .having((e) => e.errorCode, 'errorCode', ErrorCode.general)
              .having((e) => e.message, 'message', 'Split SDK ready timed out'),
        ),
      );
    });

    test('accepts empty context without trafficType', () async {
      final initFuture = provider.initialize(EvaluationContext.empty);
      await _pumpMicrotasks();
      factory.defaultClient.simulateReady();
      await expectLater(initFuture, completes);
    });
  });

  group('resolveBooleanValue', () {
    test('treatment "on" returns true', () {
      factory.defaultClient.setTreatment(
        const EvaluationResult(treatment: 'on'),
      );

      final result = provider.resolveBooleanValue('flag_a', false, _ctx());

      expect(result.value, isTrue);
      expect(result.variant, equals('on'));
      expect(result.reason, equals('TARGETING_MATCH'));
      expect(result.flagMetadata['config'], equals(''));
      expect(result.errorCode, isNull);
    });

    test('treatment "off" returns false', () {
      factory.defaultClient.setTreatment(
        const EvaluationResult(treatment: 'off'),
      );

      final result = provider.resolveBooleanValue('flag_a', true, _ctx());

      expect(result.value, isFalse);
    });

    test('invalid boolean treatment throws parseError', () {
      factory.defaultClient.setTreatment(
        const EvaluationResult(treatment: 'invalid'),
      );

      expect(
        () => provider.resolveBooleanValue('flag_a', false, _ctx()),
        throwsA(
          isA<OpenFeatureException>().having(
            (e) => e.errorCode,
            'errorCode',
            ErrorCode.parseError,
          ),
        ),
      );
    });
  });

  group('resolveStringValue', () {
    test('returns treatment string directly', () {
      factory.defaultClient.setTreatment(
        const EvaluationResult(treatment: 'variant_a'),
      );

      final result = provider.resolveStringValue('flag_a', 'default', _ctx());

      expect(result.value, equals('variant_a'));
      expect(result.variant, equals('variant_a'));
      expect(result.reason, equals('TARGETING_MATCH'));
    });
  });

  group('resolveIntegerValue', () {
    test('parses treatment "42" as 42', () {
      factory.defaultClient.setTreatment(
        const EvaluationResult(treatment: '42'),
      );

      final result = provider.resolveIntegerValue('flag_a', 0, _ctx());

      expect(result.value, equals(42));
    });

    test('treatment "1.5" throws parseError', () {
      factory.defaultClient.setTreatment(
        const EvaluationResult(treatment: '1.5'),
      );

      expect(
        () => provider.resolveIntegerValue('flag_a', 0, _ctx()),
        throwsA(
          isA<OpenFeatureException>().having(
            (e) => e.errorCode,
            'errorCode',
            ErrorCode.parseError,
          ),
        ),
      );
    });
  });

  group('resolveDoubleValue', () {
    test('parses treatment "1.5" as 1.5', () {
      factory.defaultClient.setTreatment(
        const EvaluationResult(treatment: '1.5'),
      );

      final result = provider.resolveDoubleValue('flag_a', 0.0, _ctx());

      expect(result.value, equals(1.5));
    });
  });

  group('resolveStructureValue', () {
    test('parses JSON object', () {
      factory.defaultClient.setTreatment(
        const EvaluationResult(treatment: '{"a":1}'),
      );

      final result = provider.resolveStructureValue('flag_a', const {}, _ctx());

      expect(result.value, equals({'a': 1}));
    });
  });

  group('resolve — evaluation errors propagate', () {
    test('empty flagKey throws flagNotFound', () {
      expect(
        () => provider.resolveStringValue('', 'def', _ctx()),
        throwsA(
          isA<OpenFeatureException>()
              .having((e) => e.errorCode, 'errorCode', ErrorCode.flagNotFound)
              .having(
                (e) => e.message,
                'message',
                'flagKey must be a non-empty string',
              ),
        ),
      );
    });

    test('control treatment throws flagNotFound', () {
      factory.defaultClient.setTreatment(
        const EvaluationResult(treatment: 'control'),
      );

      expect(
        () => provider.resolveStringValue('flag_a', 'def', _ctx()),
        throwsA(
          isA<OpenFeatureException>()
              .having((e) => e.errorCode, 'errorCode', ErrorCode.flagNotFound)
              .having((e) => e.message, 'message', controlValueErrorMessage),
        ),
      );
    });
  });

  group('resolve — invalid context propagates', () {
    for (final bad in <Object>['', ' ', 42]) {
      test('trafficType $bad does not reject evaluation (CTX-04)', () {
        factory.defaultClient.setTreatment(
          const EvaluationResult(treatment: 'on'),
        );
        final ctx = EvaluationContext(
          attributes: {'trafficType': bad, 'plan': 'pro'},
        );

        final result = provider.resolveBooleanValue('flag_a', false, ctx);

        expect(result.value, isTrue);
        expect(factory.defaultClient.calls.single.attributes, {'plan': 'pro'});
      });
    }

    test('evaluation succeeds when context has no trafficType', () {
      factory.defaultClient.setTreatment(
        const EvaluationResult(treatment: 'on'),
      );
      final ctx = EvaluationContext(attributes: {});

      final result = provider.resolveBooleanValue('flag_a', false, ctx);

      expect(result.value, isTrue);
      expect(result.variant, equals('on'));
    });
  });

  group('onContextChanged', () {
    test('same targetingKey is a no-op', () async {
      final ctx1 = _ctx(targetingKey: 'a');
      final ctx2 = _ctx(targetingKey: 'a');

      await provider.onContextChanged(ctx1, ctx2);

      expect(factory.clientsByKey.length, equals(1));
    });

    test('null new targetingKey is a no-op', () async {
      final ctx1 = _ctx(targetingKey: 'a');
      final ctx2 = _ctx();

      await provider.onContextChanged(ctx1, ctx2);

      expect(factory.clientsByKey.length, equals(1));
    });

    test(
      'different targetingKey creates new client and emits contextChanged',
      () async {
        final events = <ProviderEvent>[];
        final sub = provider.events.listen(events.add);

        final ctx1 = _ctx(targetingKey: 'a');
        final ctx2 = _ctx(targetingKey: 'b');

        final changeFuture = provider.onContextChanged(ctx1, ctx2);
        await _pumpMicrotasks();

        factory.clientsByKey['b']!.simulateReady();
        await changeFuture;
        await _pumpMicrotasks(); // Ensure all events are delivered

        expect(factory.clientsByKey.containsKey('b'), isTrue);
        expect(
          events
              .where((e) => e.type == ProviderEventType.contextChanged)
              .length,
          equals(1),
        );

        await sub.cancel();
      },
    );

    test('different targetingKey where new client times out errors', () async {
      final ctx1 = _ctx(targetingKey: 'a');
      final ctx2 = _ctx(targetingKey: 'b');

      final changeFuture = provider.onContextChanged(ctx1, ctx2);
      await _pumpMicrotasks();
      factory.clientsByKey['b']!.simulateTimeout();

      await expectLater(
        changeFuture,
        throwsA(
          isA<OpenFeatureException>()
              .having((e) => e.errorCode, 'errorCode', ErrorCode.general)
              .having((e) => e.message, 'message', 'Split SDK ready timed out'),
        ),
      );
    });

    test(
      'onContextChanged timeout emits PROVIDER_ERROR event (spec §2.8.4)',
      () async {
        final events = <ProviderEvent>[];
        final sub = provider.events.listen(events.add);

        final ctx1 = _ctx(targetingKey: 'a');
        final ctx2 = _ctx(targetingKey: 'b');

        final changeFuture = provider.onContextChanged(ctx1, ctx2);
        await _pumpMicrotasks();
        factory.clientsByKey['b']!.simulateTimeout();

        await expectLater(changeFuture, throwsA(isA<OpenFeatureException>()));
        await _pumpMicrotasks();

        expect(
          events.map((e) => e.type),
          contains(ProviderEventType.error),
          reason:
              'Spec §2.8.4 requires PROVIDER_ERROR to be emitted when '
              'onContextChanged terminates abnormally.',
        );
        final errorEvent = events.firstWhere(
          (e) => e.type == ProviderEventType.error,
        );
        expect(errorEvent.errorCode, equals(ErrorCode.general));
        expect(errorEvent.message, equals('Split SDK ready timed out'));

        await sub.cancel();
      },
    );
  });

  group('shutdown', () {
    test('calls factory.destroy and closes events stream', () async {
      await provider.shutdown();

      expect(factory.destroyCallCount, equals(1));

      // Verify stream is closed by trying to listen
      var streamCompleted = false;
      provider.events.listen(
        null,
        onDone: () {
          streamCompleted = true;
        },
      );
      await _pumpMicrotasks();
      expect(streamCompleted, isTrue);
    });

    test('update after shutdown does not reach new subscribers', () async {
      final events = <ProviderEvent>[];

      await provider.shutdown();

      // Attach listener after shutdown
      final sub = provider.events.listen(events.add);

      // Simulate an update (should not be delivered)
      factory.defaultClient.simulateUpdate(['x']);
      await _pumpMicrotasks();

      expect(events, isEmpty);

      await sub.cancel();
    });

    test(
      'shutdown is idempotent — second call is a no-op (spec §2.5.3)',
      () async {
        final initFuture = provider.initialize(EvaluationContext.empty);
        await _pumpMicrotasks();
        factory.defaultClient.simulateReady();
        await initFuture;

        await provider.shutdown();
        await expectLater(provider.shutdown(), completes);
        expect(factory.destroyCallCount, equals(1));
      },
    );

    test(
      'initialize after shutdown throws — provider is uninitialized (spec §2.5.2)',
      () async {
        final initFuture = provider.initialize(EvaluationContext.empty);
        await _pumpMicrotasks();
        factory.defaultClient.simulateReady();
        await initFuture;

        await provider.shutdown();

        await expectLater(
          provider.initialize(EvaluationContext.empty),
          throwsA(
            isA<OpenFeatureException>()
                .having((e) => e.errorCode, 'errorCode', ErrorCode.general)
                .having(
                  (e) => e.message,
                  'message',
                  'Provider has been shut down',
                ),
          ),
        );
      },
    );
  });

  group('track', () {
    test('empty event name throws parseError', () {
      expect(
        () => provider.track('', _ctx()),
        throwsA(
          isA<OpenFeatureException>()
              .having((e) => e.errorCode, 'errorCode', ErrorCode.parseError)
              .having(
                (e) => e.message,
                'message',
                'Missing eventName, required to track',
              ),
        ),
      );

      expect(factory.defaultClient.trackCalls, isEmpty);
    });

    test('track with value and attributes', () {
      provider.track(
        'event1',
        _ctx(trafficType: 'account'),
        details: TrackingEventDetails(value: 1.5, attributes: {'k': 'v'}),
      );

      expect(factory.defaultClient.trackCalls.length, equals(1));
      final call = factory.defaultClient.trackCalls[0];
      expect(call.eventType, equals('event1'));
      expect(call.trafficType, equals('account'));
      expect(call.value, equals(1.5));
      expect(call.properties, equals({'k': 'v'}));
    });

    test('C8-6 track with bucketingKey is unchanged', () async {
      final ctx = _ctx(targetingKey: 'u1', extra: {'bucketingKey': 'b1'});
      final f = provider.initialize(ctx);
      await _pumpMicrotasks();
      final bound = factory.clientsByKey['u1#b1']!;
      bound.simulateReady();
      await f;

      provider.track(
        'checkout',
        ctx,
        details: TrackingEventDetails(value: 1, attributes: {'p': 1}),
      );

      expect(bound.trackCalls, hasLength(1));
      final call = bound.trackCalls.single;
      expect(call.eventType, 'checkout');
      expect(call.trafficType, 'user');
      expect(call.value, 1.0);
      expect(call.properties, {'p': 1});
      expect(call.properties.toString(), isNot(contains('b1')));
    });

    test('track without details', () {
      provider.track('event2', _ctx());

      expect(factory.defaultClient.trackCalls.length, equals(1));
      final call = factory.defaultClient.trackCalls[0];
      expect(call.eventType, equals('event2'));
      expect(call.trafficType, equals('user'));
      expect(call.value, isNull);
      expect(call.properties, isNull);
    });

    test('int value is converted to double', () {
      provider.track(
        'event3',
        _ctx(),
        details: TrackingEventDetails(value: 42),
      );

      expect(factory.defaultClient.trackCalls.length, equals(1));
      expect(factory.defaultClient.trackCalls[0].value, equals(42.0));
    });

    test('track with no trafficType throws missingTrafficTypeMessage', () {
      final ctx = EvaluationContext(attributes: {});

      expect(
        () => provider.track('event_no_tt', ctx),
        throwsA(
          isA<OpenFeatureException>()
              .having((e) => e.errorCode, 'errorCode', ErrorCode.invalidContext)
              .having((e) => e.message, 'message', missingTrafficTypeMessage),
        ),
      );

      expect(factory.defaultClient.trackCalls, isEmpty);
    });

    test('track with no trafficType prints diagnostic before throwing', () {
      final ctx = EvaluationContext(attributes: {});
      final logs = _capturePrints(() {
        expect(
          () => provider.track('event_no_tt', ctx),
          throwsA(isA<OpenFeatureException>()),
        );
      });

      expect(logs, hasLength(1));
      expect(logs.single, contains(missingTrafficTypeMessage));
      expect(logs.single, contains('split_openfeature_provider'));
    });

    test('track with valid trafficType does not print diagnostic', () {
      final logs = _capturePrints(() {
        provider.track('event_ok', _ctx());
      });

      expect(logs, isEmpty);
    });

    for (final bad in <Object>['', ' ', 42]) {
      test('track with trafficType "$bad" is refused and logged once', () {
        final ctx = EvaluationContext(attributes: {'trafficType': bad});
        late Object error;
        final logs = _capturePrints(() {
          try {
            provider.track('event_bad_tt', ctx);
          } catch (e) {
            error = e;
          }
        });

        expect(
          error,
          isA<OpenFeatureException>()
              .having((e) => e.errorCode, 'errorCode', ErrorCode.invalidContext)
              .having((e) => e.message, 'message', invalidTrafficTypeMessage),
        );
        expect(logs, hasLength(1));
        expect(logs.single, startsWith('[split_openfeature_provider] '));
        expect(factory.defaultClient.trackCalls, isEmpty);
      });
    }

    test('track with empty event name logs exactly once', () {
      final logs = _capturePrints(() {
        expect(() => provider.track('', _ctx()), throwsA(isA<Exception>()));
      });
      expect(logs, hasLength(1));
      expect(logs.single, startsWith('[split_openfeature_provider] '));
    });

    test('track with missing trafficType logs exactly once', () {
      final logs = _capturePrints(() {
        expect(
          () => provider.track('e', EvaluationContext(attributes: {})),
          throwsA(isA<Exception>()),
        );
      });
      expect(logs, hasLength(1));
      expect(logs.single, contains(missingTrafficTypeMessage));
    });

    test('empty event name is checked before missing trafficType', () {
      final ctx = EvaluationContext(attributes: {});

      expect(
        () => provider.track('', ctx),
        throwsA(
          isA<OpenFeatureException>()
              .having((e) => e.errorCode, 'errorCode', ErrorCode.parseError)
              .having(
                (e) => e.message,
                'message',
                'Missing eventName, required to track',
              ),
        ),
      );

      expect(factory.defaultClient.trackCalls, isEmpty);
    });
  });
}

// Helpers

Future<void> _pumpMicrotasks() async {
  for (var i = 0; i < 4; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

List<String> _capturePrints(void Function() body) {
  final captured = <String>[];
  runZoned(
    body,
    zoneSpecification: ZoneSpecification(
      print: (self, parent, zone, line) => captured.add(line),
    ),
  );
  return captured;
}

EvaluationContext _ctx({
  String? targetingKey,
  String trafficType = 'user',
  Map<String, Object?> extra = const {},
}) => EvaluationContext(
  targetingKey: targetingKey,
  attributes: {'trafficType': trafficType, ...extra},
);
