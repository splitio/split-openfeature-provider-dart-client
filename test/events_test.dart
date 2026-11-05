import 'dart:async';

import 'package:test/test.dart';
import 'package:openfeature_dart_client_sdk/openfeature_dart_client_sdk.dart';
import 'package:split_openfeature_provider_dart_client/src/events.dart';
import 'support/fake_split_client.dart';

void main() {
  /// Flush the microtask queue and any pending timers to observe async emissions.
  Future<void> flushMicrotasks() async {
    await Future<void>.delayed(Duration.zero);
  }

  group('attachSplitReadyHandlers', () {
    late FakeSplitClient fake;
    late StreamController<ProviderEvent> controller;
    late List<ProviderEvent> events;
    late int readyCount;
    late int timeoutCount;

    setUp(() {
      fake = FakeSplitClient();
      controller = StreamController<ProviderEvent>.broadcast(sync: true);
      events = <ProviderEvent>[];
      controller.stream.listen(events.add);
      readyCount = 0;
      timeoutCount = 0;
    });

    test(
      'Emits ready then calls onSdkReady when ready future completes',
      () async {
        attachSplitReadyHandlers(
          fake,
          controller,
          onSdkReady: () => readyCount++,
          onSdkTimedOut: () => timeoutCount++,
        );

        fake.simulateReady();
        await flushMicrotasks();

        expect(events.length, equals(1));
        expect(events.single.type, equals(ProviderEventType.ready));
        expect(events.single.metadata, isEmpty);
        expect(events.single.flagsChanged, isEmpty);
        expect(readyCount, equals(1));
        expect(timeoutCount, equals(0));
      },
    );

    test('Ordering: event emitted before callback', () async {
      final order = <String>[];
      controller.stream.listen((_) => order.add('event'));

      attachSplitReadyHandlers(
        fake,
        controller,
        onSdkReady: () => order.add('callback'),
        onSdkTimedOut: () {},
      );

      fake.simulateReady();
      await flushMicrotasks();

      expect(order, equals(['event', 'callback']));
    });

    test('Calls onSdkTimedOut when timeout future completes', () async {
      attachSplitReadyHandlers(
        fake,
        controller,
        onSdkReady: () => readyCount++,
        onSdkTimedOut: () => timeoutCount++,
      );

      fake.simulateTimeout();
      await flushMicrotasks();

      expect(events.length, equals(1));
      expect(events.single.type, equals(ProviderEventType.error));
      expect(readyCount, equals(0));
      expect(timeoutCount, equals(1));
    });

    test(
      'Emits error event before onSdkTimedOut when timeout future completes',
      () async {
        final order = <String>[];
        controller.stream.listen((e) => order.add('event:${e.type.name}'));

        attachSplitReadyHandlers(
          fake,
          controller,
          onSdkReady: () => order.add('callback:ready'),
          onSdkTimedOut: () => order.add('callback:timedOut'),
        );

        fake.simulateTimeout();
        await flushMicrotasks();

        expect(order, equals(['event:error', 'callback:timedOut']));
        expect(events.length, equals(1));
        expect(events.single.type, equals(ProviderEventType.error));
        expect(events.single.errorCode, equals(ErrorCode.general));
        expect(events.single.message, equals('Split SDK ready timed out'));
        expect(events.single.flagsChanged, isEmpty);
      },
    );

    test('First-wins: ready then timeout', () async {
      attachSplitReadyHandlers(
        fake,
        controller,
        onSdkReady: () => readyCount++,
        onSdkTimedOut: () => timeoutCount++,
      );

      fake.simulateReady();
      await flushMicrotasks();
      fake.simulateTimeout();
      await flushMicrotasks();

      expect(readyCount, equals(1));
      expect(timeoutCount, equals(0));
      expect(events.length, equals(1));
    });

    test('Recovery: timeout then late ready emits error then ready', () async {
      attachSplitReadyHandlers(
        fake,
        controller,
        onSdkReady: () => readyCount++,
        onSdkTimedOut: () => timeoutCount++,
      );

      fake.simulateTimeout();
      await flushMicrotasks();
      fake.simulateReady();
      await flushMicrotasks();

      expect(timeoutCount, equals(1));
      expect(readyCount, equals(1));
      expect(
        events.map((e) => e.type),
        equals([ProviderEventType.error, ProviderEventType.ready]),
      );
    });

    test('readyEventType overrides the emitted type', () async {
      attachSplitReadyHandlers(
        fake,
        controller,
        readyEventType: () => ProviderEventType.contextChanged,
        onSdkReady: () {},
        onSdkTimedOut: () {},
      );
      fake.simulateReady();
      await flushMicrotasks();
      expect(events.single.type, equals(ProviderEventType.contextChanged));
    });

    test(
      'Stale client (isCurrent false): events dropped, callbacks run',
      () async {
        attachSplitReadyHandlers(
          fake,
          controller,
          isCurrent: () => false,
          onSdkReady: () => readyCount++,
          onSdkTimedOut: () => timeoutCount++,
        );
        fake.simulateTimeout();
        await flushMicrotasks();
        fake.simulateReady();
        await flushMicrotasks();
        expect(events, isEmpty);
        expect(timeoutCount, equals(1));
        expect(readyCount, equals(1));
      },
    );

    test('Closed controller: ready and timeout do not throw', () async {
      final fake2 = FakeSplitClient();
      attachSplitReadyHandlers(
        fake2,
        controller,
        onSdkReady: () => readyCount++,
        onSdkTimedOut: () => timeoutCount++,
      );
      await controller.close();
      fake2.simulateTimeout();
      fake2.simulateReady();
      await flushMicrotasks();
      expect(events, isEmpty);
    });
  });

  group('attachSplitUpdateHandler', () {
    late FakeSplitClient fake;
    late StreamController<ProviderEvent> controller;
    late List<ProviderEvent> events;

    setUp(() {
      fake = FakeSplitClient();
      controller = StreamController<ProviderEvent>.broadcast(sync: true);
      events = <ProviderEvent>[];
      controller.stream.listen(events.add);
    });

    test('Emits configurationChanged for one update', () async {
      attachSplitUpdateHandler(fake, controller);

      fake.simulateUpdate(['a', 'b']);
      await flushMicrotasks();

      expect(events.length, equals(1));
      expect(
        events.single.type,
        equals(ProviderEventType.configurationChanged),
      );
      expect(events.single.flagsChanged, equals(['a', 'b']));
      expect(events.single.metadata, isEmpty);
    });

    test('Multiple updates produce multiple events, in order', () async {
      attachSplitUpdateHandler(fake, controller);

      fake.simulateUpdate(['a']);
      fake.simulateUpdate(['b', 'c']);
      await flushMicrotasks();

      expect(events.length, equals(2));
      expect(events[0].flagsChanged, equals(['a']));
      expect(events[1].flagsChanged, equals(['b', 'c']));
    });

    test('Empty update list emits an event with empty flagsChanged', () async {
      attachSplitUpdateHandler(fake, controller);

      fake.simulateUpdate(<String>[]);
      await flushMicrotasks();

      expect(events.length, equals(1));
      expect(events.single.flagsChanged, isEmpty);
    });

    test('Subscription cancellation stops emission', () async {
      final subscription = attachSplitUpdateHandler(fake, controller);

      await subscription.cancel();

      fake.simulateUpdate(['x']);
      await flushMicrotasks();

      expect(events, isEmpty);
    });
  });
}
