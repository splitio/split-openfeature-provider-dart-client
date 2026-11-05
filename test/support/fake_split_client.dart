import 'dart:async';

import 'package:splitio_client_side/splitio_client_side.dart';

/// A hand-rolled fake SplitClient for testing. Stubs getTreatmentWithConfig;
/// all other abstract methods throw UnimplementedError.
final class FakeSplitClient implements SplitClient {
  final Completer<void> readyCompleter = Completer<void>();
  final Completer<void> timeoutCompleter = Completer<void>();
  final StreamController<List<String>> updatesController =
      StreamController<List<String>>.broadcast();
  bool _disposed = false;
  final List<GetTreatmentWithConfigCall> calls = [];

  EvaluationResult Function(String flag, Map<String, Object?>? attrs)
  treatmentBuilder = (_, _) => const EvaluationResult(treatment: 'control');

  void setTreatment(EvaluationResult next) {
    treatmentBuilder = (_, _) => next;
  }

  @override
  EvaluationResult getTreatmentWithConfig(
    String flag, {
    Map<String, Object?>? attributes,
    EvaluationOptions? opts,
  }) {
    calls.add(
      GetTreatmentWithConfigCall(
        flag: flag,
        attributes: attributes,
        opts: opts,
      ),
    );
    return treatmentBuilder(flag, attributes);
  }

  @override
  String getTreatment(
    String flag, {
    Map<String, Object?>? attributes,
    EvaluationOptions? opts,
  }) => throw UnimplementedError('FakeSplitClient.getTreatment not stubbed');

  @override
  Map<String, String> getTreatments(
    List<String> flags, {
    Map<String, Object?>? attributes,
    EvaluationOptions? opts,
  }) => throw UnimplementedError('FakeSplitClient.getTreatments not stubbed');

  @override
  Map<String, String> getTreatmentsByFlagSets(
    List<String> flagSets, {
    Map<String, Object?>? attributes,
    EvaluationOptions? opts,
  }) => throw UnimplementedError(
    'FakeSplitClient.getTreatmentsByFlagSets not stubbed',
  );

  @override
  Map<String, EvaluationResult> getTreatmentsWithConfig(
    List<String> flags, {
    Map<String, Object?>? attributes,
    EvaluationOptions? opts,
  }) => throw UnimplementedError(
    'FakeSplitClient.getTreatmentsWithConfig not stubbed',
  );

  @override
  Map<String, EvaluationResult> getTreatmentsWithConfigByFlagSets(
    List<String> flagSets, {
    Map<String, Object?>? attributes,
    EvaluationOptions? opts,
  }) => throw UnimplementedError(
    'FakeSplitClient.getTreatmentsWithConfigByFlagSets not stubbed',
  );

  final List<TrackCall> trackCalls = [];

  @override
  bool track(
    String eventType,
    String trafficType, {
    double? value,
    Map<String, Object?>? properties,
  }) {
    trackCalls.add(
      TrackCall(
        eventType: eventType,
        trafficType: trafficType,
        value: value,
        properties: properties,
      ),
    );
    return true;
  }

  @override
  Future<void> whenReady() => readyCompleter.future;

  @override
  Future<void> whenTimeout() => timeoutCompleter.future;

  @override
  Stream<List<String>> whenUpdated() => updatesController.stream;

  @override
  Future<void> flush() =>
      throw UnimplementedError('FakeSplitClient.flush not stubbed');

  @override
  Future<void> destroy() async {
    if (_disposed) return;
    _disposed = true;
    await updatesController.close();
  }

  /// Test helper: completes the ready future.
  void simulateReady() {
    if (!readyCompleter.isCompleted) readyCompleter.complete();
  }

  /// Test helper: completes the timeout future.
  void simulateTimeout() {
    if (!timeoutCompleter.isCompleted) timeoutCompleter.complete();
  }

  /// Test helper: emits a flag-update event.
  void simulateUpdate(List<String> flags) {
    updatesController.add(List<String>.unmodifiable(flags));
  }
}

final class GetTreatmentWithConfigCall {
  final String flag;
  final Map<String, Object?>? attributes;
  final EvaluationOptions? opts;

  const GetTreatmentWithConfigCall({
    required this.flag,
    required this.attributes,
    required this.opts,
  });
}

final class TrackCall {
  final String eventType;
  final String trafficType;
  final double? value;
  final Map<String, Object?>? properties;

  TrackCall({
    required this.eventType,
    required this.trafficType,
    this.value,
    this.properties,
  });
}
