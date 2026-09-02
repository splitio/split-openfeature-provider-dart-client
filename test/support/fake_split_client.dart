import 'package:splitio_client_side/splitio_client_side.dart';

/// A hand-rolled fake SplitClient for testing. Stubs getTreatmentWithConfig;
/// all other abstract methods throw UnimplementedError.
final class FakeSplitClient implements SplitClient {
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
  List<String> getTreatments(
    List<String> flags, {
    Map<String, Object?>? attributes,
    EvaluationOptions? opts,
  }) => throw UnimplementedError('FakeSplitClient.getTreatments not stubbed');

  @override
  List<String> getTreatmentsByFlagSets(
    List<String> flagSets, {
    Map<String, Object?>? attributes,
    EvaluationOptions? opts,
  }) => throw UnimplementedError(
    'FakeSplitClient.getTreatmentsByFlagSets not stubbed',
  );

  @override
  List<EvaluationResult> getTreatmentsWithConfig(
    List<String> flags, {
    Map<String, Object?>? attributes,
    EvaluationOptions? opts,
  }) => throw UnimplementedError(
    'FakeSplitClient.getTreatmentsWithConfig not stubbed',
  );

  @override
  List<EvaluationResult> getTreatmentsWithConfigByFlagSets(
    List<String> flagSets, {
    Map<String, Object?>? attributes,
    EvaluationOptions? opts,
  }) => throw UnimplementedError(
    'FakeSplitClient.getTreatmentsWithConfigByFlagSets not stubbed',
  );

  @override
  bool track(
    String eventType,
    String trafficType, {
    double? value,
    Map<String, Object?>? properties,
  }) => throw UnimplementedError('FakeSplitClient.track not stubbed');

  @override
  Future<void> whenReady() =>
      throw UnimplementedError('FakeSplitClient.whenReady not stubbed');

  @override
  Future<void> whenTimeout() =>
      throw UnimplementedError('FakeSplitClient.whenTimeout not stubbed');

  @override
  Stream<List<String>> whenUpdated() =>
      throw UnimplementedError('FakeSplitClient.whenUpdated not stubbed');

  @override
  Future<void> flush() =>
      throw UnimplementedError('FakeSplitClient.flush not stubbed');

  @override
  Future<void> destroy() =>
      throw UnimplementedError('FakeSplitClient.destroy not stubbed');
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
