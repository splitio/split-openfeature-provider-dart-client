import 'dart:async';

import 'package:openfeature_dart_client_sdk/openfeature_dart_client_sdk.dart';
import 'package:splitio_client_side/splitio_client_side.dart';

import 'context.dart';
import 'evaluation.dart';
import 'events.dart';
import 'parsers.dart';
import 'split_key.dart';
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
  // Pending initialize / onContextChanged results; shutdown rejects them so
  // setProviderAndWait and setContext never wait for a ready that shutdown
  // suppresses.
  Completer<void>? _pendingInit;
  Completer<void>? _pendingContextChange;

  @override
  ProviderMetadata get metadata => const ProviderMetadata(name: 'split');

  @override
  List<Hook> get hooks => const [];

  @override
  Stream<ProviderEvent> get events => _events.stream;

  @override
  Future<void> initialize(EvaluationContext context, {String? domain}) {
    if (_shutdownCalled) {
      return Future.error(_shutDownException());
    }
    // Evaluate for the initial context's key from the first evaluation.
    // SplitFactory.client(key) caches per key, so the factory's own key
    // returns the existing default client.
    final initialKey = _splitKeyFor(context);
    if (initialKey != null) {
      _client = _factory.client(initialKey);
    }
    final client = _client;
    final ready = _pendingInit = Completer<void>();
    attachSplitReadyHandlers(
      client,
      _events,
      isCurrent: () => _isCurrent(client),
      onSdkReady: () {
        if (!ready.isCompleted) ready.complete();
      },
      onSdkTimedOut: () {
        if (!ready.isCompleted) ready.completeError(_timeoutException());
      },
    );
    _updateSubscription = attachSplitUpdateHandler(client, _events);
    return ready.future;
  }

  /// Split key for [context] (targeting key + valid bucketingKey), or null
  /// when it has no targeting key. Warns here, once per context, when its
  /// bucketingKey cannot be used: evaluations reuse the context.
  static Key? _splitKeyFor(EvaluationContext context) {
    final warning = bucketingKeyWarning(context);
    if (warning != null) {
      // ignore: avoid_print
      print('[split_openfeature_provider] $warning');
    }
    return toSplitKey(transformContext(context));
  }

  bool _isCurrent(SplitClient client) =>
      !_shutdownCalled && identical(client, _client);

  void _emit(ProviderEventType type) {
    if (_shutdownCalled || _events.isClosed) return;
    _events.add(ProviderEvent(type: type));
  }

  static OpenFeatureException _shutDownException() => OpenFeatureException(
    'Provider has been shut down',
    errorCode: ErrorCode.general,
  );

  static OpenFeatureException _timeoutException() => OpenFeatureException(
    'Split SDK ready timed out',
    errorCode: ErrorCode.general,
  );

  Consumer _consumerForEvaluation(EvaluationContext context) {
    if (_shutdownCalled) {
      throw OpenFeatureException(
        notReadyMessage,
        errorCode: ErrorCode.providerNotReady,
      );
    }
    return transformContext(context);
  }

  @override
  ResolutionDetails<bool> resolveBooleanValue(
    String flagKey,
    bool defaultValue,
    EvaluationContext context,
  ) {
    final d = evaluateTreatment(
      _client,
      flagKey,
      _consumerForEvaluation(context),
    );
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
  ) => evaluateTreatment(_client, flagKey, _consumerForEvaluation(context));

  @override
  ResolutionDetails<int> resolveIntegerValue(
    String flagKey,
    int defaultValue,
    EvaluationContext context,
  ) {
    final d = evaluateTreatment(
      _client,
      flagKey,
      _consumerForEvaluation(context),
    );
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
    final d = evaluateTreatment(
      _client,
      flagKey,
      _consumerForEvaluation(context),
    );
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
    final d = evaluateTreatment(
      _client,
      flagKey,
      _consumerForEvaluation(context),
    );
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
    // A key change is a targeting key or effective bucketing key change.
    final newKey = _splitKeyFor(newContext);
    if (newKey == null ||
        newKey == toSplitKey(transformContext(previousContext))) {
      _emit(ProviderEventType.contextChanged);
      return;
    }

    // The OF client SDK never emits reconciling itself.
    _emit(ProviderEventType.reconciling);

    await _updateSubscription?.cancel();
    _updateSubscription = null;
    if (_shutdownCalled) throw _shutDownException();
    final client = _factory.client(newKey);
    _client = client;

    // Only the first outcome settles this call. If the client times out and
    // becomes ready later, the late ready is forwarded as `ready` (recovery
    // from ERROR), not `contextChanged`: that call has already failed.
    final settled = _pendingContextChange = Completer<void>();
    attachSplitReadyHandlers(
      client,
      _events,
      isCurrent: () => _isCurrent(client),
      readyEventType: () => settled.isCompleted
          ? ProviderEventType.ready
          : ProviderEventType.contextChanged,
      onSdkReady: () {
        if (!settled.isCompleted) settled.complete();
      },
      onSdkTimedOut: () {
        if (!settled.isCompleted) settled.completeError(_timeoutException());
      },
    );
    _updateSubscription = attachSplitUpdateHandler(client, _events);
    return settled.future;
  }

  @override
  Future<void> shutdown() async {
    if (_shutdownCalled) return;
    _shutdownCalled = true;
    _rejectPending();
    await _updateSubscription?.cancel();
    _updateSubscription = null;
    await _factory.destroy();
    await _events.close();
  }

  /// Rejects a pending initialize / onContextChanged with a shut-down error,
  /// emitting `error` first (spec §2.8.3) when anything was pending.
  void _rejectPending() {
    final pending = [
      _pendingInit,
      _pendingContextChange,
    ].whereType<Completer<void>>().where((c) => !c.isCompleted).toList();
    if (pending.isEmpty) return;
    if (!_events.isClosed) {
      _events.add(
        ProviderEvent(
          type: ProviderEventType.error,
          errorCode: ErrorCode.general,
          message: _shutDownException().message,
        ),
      );
    }
    for (final c in pending) {
      c.completeError(_shutDownException());
    }
  }

  @override
  void track(
    String trackingEventName,
    EvaluationContext context, {
    TrackingEventDetails? details,
  }) {
    // OpenFeatureClient.track swallows exceptions per spec, so every
    // refusal is logged once here to keep it observable.
    final Consumer consumer;
    try {
      if (trackingEventName.isEmpty) {
        throw OpenFeatureException(
          'Missing eventName, required to track',
          errorCode: ErrorCode.parseError,
        );
      }
      final raw = context.attributes['trafficType'];
      if (raw == null) {
        throw OpenFeatureException(
          missingTrafficTypeMessage,
          errorCode: ErrorCode.invalidContext,
        );
      }
      if (raw is! String || raw.trim().isEmpty) {
        throw OpenFeatureException(
          invalidTrafficTypeMessage,
          errorCode: ErrorCode.invalidContext,
        );
      }
      consumer = transformContext(context);
    } on OpenFeatureException catch (e) {
      // ignore: avoid_print
      print('[split_openfeature_provider] ${e.message}');
      rethrow;
    }
    _client.track(
      trackingEventName,
      consumer.trafficType!,
      value: details?.value?.toDouble(),
      properties: details?.attributes,
    );
  }
}
