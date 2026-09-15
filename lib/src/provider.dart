import 'dart:async';

import 'package:openfeature_dart_client_sdk/openfeature_dart_client_sdk.dart';
import 'package:splitio_client_side/splitio_client_side.dart';

import 'context.dart';
import 'evaluation.dart';
import 'events.dart';
import 'parsers.dart';
import 'types.dart';

/// Split OpenFeature provider (client-side / static-context).
///
/// Consumers construct a fully-configured [SplitFactory] and pass it to
/// this provider; the provider does not own SDK-key/config concerns.
///
/// Divergences from the JS reference provider:
///  - Traffic type is optional on EvaluationContext but REQUIRED when
///    calling track() (see context.dart / RESOURCES.md §3 decision #6).
///    JS defaults to 'user'; Dart requires explicit trafficType at track() time.
///  - Split Dart SDK exposes no SDK_READY_FROM_CACHE equivalent, so this
///    provider never emits ProviderEventType.stale (RESOURCES.md §8).
///  - track() calls SplitClient.track(eventType, trafficType, ...) — the
///    Dart SDK's parameter order is opposite to JS, which reversed them.
final class OpenFeatureSplitProvider
    implements
        FeatureProvider,
        InitializableProvider,
        ShutdownProvider,
        ContextReconciliationProvider,
        ProviderEventSource,
        ProviderHooks,
        TrackingProvider {
  OpenFeatureSplitProvider(this._factory) : _client = _factory.client();

  final SplitFactory _factory;
  SplitClient _client;
  final StreamController<ProviderEvent> _events =
      StreamController<ProviderEvent>.broadcast();
  StreamSubscription<List<String>>? _updateSubscription;
  bool _shutdownCalled = false;

  @override
  ProviderMetadata get metadata => const ProviderMetadata(name: 'split');

  @override
  List<Hook> get hooks => const [];

  @override
  Stream<ProviderEvent> get events => _events.stream;

  @override
  Future<void> initialize(EvaluationContext context, {String? domain}) {
    if (_shutdownCalled) {
      return Future.error(
        OpenFeatureException(
          'Provider has been shut down',
          errorCode: ErrorCode.general,
        ),
      );
    }
    final ready = Completer<void>();
    attachSplitReadyHandlers(
      _client,
      _events,
      onSdkReady: ready.complete,
      onSdkTimedOut: () => ready.completeError(
        OpenFeatureException(
          'Split SDK ready timed out',
          errorCode: ErrorCode.general,
        ),
      ),
    );
    _updateSubscription = attachSplitUpdateHandler(_client, _events);
    return ready.future;
  }

  @override
  ResolutionDetails<bool> resolveBooleanValue(
    String flagKey,
    bool defaultValue,
    EvaluationContext context,
  ) {
    final d = evaluateTreatment(_client, flagKey, transformContext(context));
    return ResolutionDetails<bool>(
      value: parseBooleanTreatment(d.value),
      variant: d.variant,
      reason: d.reason,
      flagMetadata: d.flagMetadata,
    );
  }

  @override
  ResolutionDetails<String> resolveStringValue(
    String flagKey,
    String defaultValue,
    EvaluationContext context,
  ) => evaluateTreatment(_client, flagKey, transformContext(context));

  @override
  ResolutionDetails<int> resolveIntegerValue(
    String flagKey,
    int defaultValue,
    EvaluationContext context,
  ) {
    final d = evaluateTreatment(_client, flagKey, transformContext(context));
    return ResolutionDetails<int>(
      value: parseValidInt(d.value),
      variant: d.variant,
      reason: d.reason,
      flagMetadata: d.flagMetadata,
    );
  }

  @override
  ResolutionDetails<double> resolveDoubleValue(
    String flagKey,
    double defaultValue,
    EvaluationContext context,
  ) {
    final d = evaluateTreatment(_client, flagKey, transformContext(context));
    return ResolutionDetails<double>(
      value: parseValidDouble(d.value),
      variant: d.variant,
      reason: d.reason,
      flagMetadata: d.flagMetadata,
    );
  }

  @override
  ResolutionDetails<Map<String, Object?>> resolveStructureValue(
    String flagKey,
    Map<String, Object?> defaultValue,
    EvaluationContext context,
  ) {
    final d = evaluateTreatment(_client, flagKey, transformContext(context));
    return ResolutionDetails<Map<String, Object?>>(
      value: parseValidJsonObject(d.value),
      variant: d.variant,
      reason: d.reason,
      flagMetadata: d.flagMetadata,
    );
  }

  @override
  Future<void> onContextChanged(
    EvaluationContext previousContext,
    EvaluationContext newContext,
  ) async {
    final newKey = newContext.targetingKey;
    if (newKey == null || newKey == previousContext.targetingKey) {
      _events.add(ProviderEvent(type: ProviderEventType.contextChanged));
      return;
    }

    await _updateSubscription?.cancel();
    _updateSubscription = null;
    _client = _factory.client(newKey);

    final ready = Completer<void>();
    attachSplitReadyHandlers(
      _client,
      _events,
      onSdkReady: () {
        _events.add(ProviderEvent(type: ProviderEventType.contextChanged));
        ready.complete();
      },
      onSdkTimedOut: () => ready.completeError(
        OpenFeatureException(
          'Split SDK ready timed out',
          errorCode: ErrorCode.general,
        ),
      ),
    );
    _updateSubscription = attachSplitUpdateHandler(_client, _events);
    return ready.future;
  }

  @override
  Future<void> shutdown() async {
    if (_shutdownCalled) return;
    _shutdownCalled = true;
    await _updateSubscription?.cancel();
    _updateSubscription = null;
    await _factory.destroy();
    await _events.close();
  }

  @override
  void track(
    String trackingEventName,
    EvaluationContext context, {
    TrackingEventDetails? details,
  }) {
    if (trackingEventName.isEmpty) {
      throw OpenFeatureException(
        'Missing eventName, required to track',
        errorCode: ErrorCode.parseError,
      );
    }
    final consumer = transformContext(context);
    if (consumer.trafficType == null) {
      // OpenFeatureClient.track swallows exceptions per spec, so log
      // before throwing to keep the refusal observable.
      // ignore: avoid_print
      print('[split_openfeature_provider] $missingTrafficTypeMessage');
      throw OpenFeatureException(
        missingTrafficTypeMessage,
        errorCode: ErrorCode.invalidContext,
      );
    }
    _client.track(
      trackingEventName,
      consumer.trafficType!,
      value: details?.value?.toDouble(),
      properties: details?.attributes,
    );
  }
}
