import 'package:test/test.dart';
import 'package:split_openfeature_provider_dart_client/split_openfeature_provider_dart_client.dart';
import 'package:split_openfeature_provider_dart_client/src/types.dart';
import 'package:openfeature_dart_client_sdk/openfeature_dart_client_sdk.dart';
import 'package:splitio_client_side/splitio_client_side.dart'
    hide Matcher, EvaluationContext; // Avoid collision with package:test and openfeature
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
              .having(
                (e) => e.message,
                'message',
                'Split SDK ready timed out',
              ),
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
      factory.defaultClient
          .setTreatment(const EvaluationResult(treatment: 'on'));

      final result = provider.resolveBooleanValue(
        'flag_a',
        false,
        _ctx(),
      );

      expect(result.value, isTrue);
      expect(result.variant, equals('on'));
      expect(result.reason, equals('TARGETING_MATCH'));
      expect(result.flagMetadata['config'], equals(''));
      expect(result.errorCode, isNull);
    });

    test('treatment "off" returns false', () {
      factory.defaultClient
          .setTreatment(const EvaluationResult(treatment: 'off'));

      final result = provider.resolveBooleanValue(
        'flag_a',
        true,
        _ctx(),
      );

      expect(result.value, isFalse);
    });

    test('invalid boolean treatment throws parseError', () {
      factory.defaultClient
          .setTreatment(const EvaluationResult(treatment: 'invalid'));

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
      factory.defaultClient
          .setTreatment(const EvaluationResult(treatment: 'variant_a'));

      final result = provider.resolveStringValue(
        'flag_a',
        'default',
        _ctx(),
      );

      expect(result.value, equals('variant_a'));
      expect(result.variant, equals('variant_a'));
      expect(result.reason, equals('TARGETING_MATCH'));
    });
  });

  group('resolveIntegerValue', () {
    test('parses treatment "42" as 42', () {
      factory.defaultClient
          .setTreatment(const EvaluationResult(treatment: '42'));

      final result = provider.resolveIntegerValue(
        'flag_a',
        0,
        _ctx(),
      );

      expect(result.value, equals(42));
    });

    test('treatment "1.5" throws parseError', () {
      factory.defaultClient
          .setTreatment(const EvaluationResult(treatment: '1.5'));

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
      factory.defaultClient
          .setTreatment(const EvaluationResult(treatment: '1.5'));

      final result = provider.resolveDoubleValue(
        'flag_a',
        0.0,
        _ctx(),
      );

      expect(result.value, equals(1.5));
    });
  });

  group('resolveStructureValue', () {
    test('parses JSON object', () {
      factory.defaultClient
          .setTreatment(const EvaluationResult(treatment: '{"a":1}'));

      final result = provider.resolveStructureValue(
        'flag_a',
        const {},
        _ctx(),
      );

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
      factory.defaultClient
          .setTreatment(const EvaluationResult(treatment: 'control'));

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
    test('missing trafficType throws invalidContext', () {
      final ctx = EvaluationContext(attributes: {});

      expect(
        () => provider.resolveBooleanValue('flag_a', false, ctx),
        throwsA(
          isA<OpenFeatureException>().having(
            (e) => e.errorCode,
            'errorCode',
            ErrorCode.invalidContext,
          ),
        ),
      );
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

    test('different targetingKey creates new client and emits configurationChanged', () async {
      final events = <ProviderEvent>[];
      final sub = provider.events.listen(events.add);

      final ctx1 = _ctx(targetingKey: 'a');
      final ctx2 = _ctx(targetingKey: 'b');

      final changeFuture = provider.onContextChanged(ctx1, ctx2);
      await _pumpMicrotasks();
      factory.clientsByKey['b']!.simulateReady();
      await changeFuture;

      expect(factory.clientsByKey.containsKey('b'), isTrue);
      expect(
        events.where((e) => e.type == ProviderEventType.configurationChanged).length,
        equals(1),
      );

      await sub.cancel();
    });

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
              .having(
                (e) => e.message,
                'message',
                'Split SDK ready timed out',
              ),
        ),
      );
    });
  });

  group('shutdown', () {
    test('calls factory.destroy and closes events stream', () async {
      await provider.shutdown();

      expect(factory.destroyCallCount, equals(1));

      // Verify stream is closed by trying to listen
      var streamCompleted = false;
      provider.events.listen(null, onDone: () {
        streamCompleted = true;
      });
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
        details: TrackingEventDetails(
          value: 1.5,
          attributes: {'k': 'v'},
        ),
      );

      expect(factory.defaultClient.trackCalls.length, equals(1));
      final call = factory.defaultClient.trackCalls[0];
      expect(call.eventType, equals('event1'));
      expect(call.trafficType, equals('account'));
      expect(call.value, equals(1.5));
      expect(call.properties, equals({'k': 'v'}));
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
  });
}

// Helpers

Future<void> _pumpMicrotasks() async {
  for (var i = 0; i < 4; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

EvaluationContext _ctx({
  String? targetingKey,
  String trafficType = 'user',
  Map<String, Object?> extra = const {},
}) =>
    EvaluationContext(
      targetingKey: targetingKey,
      attributes: {'trafficType': trafficType, ...extra},
    );
