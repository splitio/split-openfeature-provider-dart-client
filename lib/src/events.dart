import 'dart:async';

import 'package:openfeature_dart_client_sdk/openfeature_dart_client_sdk.dart';
import 'package:splitio_client_side/splitio_client_side.dart';

typedef ReadyCallback = void Function();
typedef TimedOutCallback = void Function();

/// Wires [client.whenReady] and [client.whenTimeout] to the provider events
/// [controller] and to lifecycle callbacks.
///
/// - Ready path: emits ProviderEventType.ready with empty metadata, then
///   invokes onSdkReady. (Empty metadata is a divergence from the JS
///   provider — the Split Dart client SDK does not expose SdkReadyMetadata.
///   See RESOURCES.md §8.)
/// - Timeout path: invokes onSdkTimedOut. Does NOT emit an error event on
///   the stream — the provider's initialize() throws on timeout and the OF
///   SDK routes that into its own error path.
///
/// First-wins: exactly one of onSdkReady / onSdkTimedOut fires, even if
/// both futures complete.
// TODO(RESOURCES.md §8): map Split's future ready-from-cache signal to
// ProviderEventType.stale when the Dart SDK exposes it.
void attachSplitReadyHandlers(
  SplitClient client,
  StreamController<ProviderEvent> controller, {
  required ReadyCallback onSdkReady,
  required TimedOutCallback onSdkTimedOut,
}) {
  var done = false;
  client.whenReady().then((_) {
    if (done) return;
    done = true;
    controller.add(ProviderEvent(type: ProviderEventType.ready));
    onSdkReady();
  });
  client.whenTimeout().then((_) {
    if (done) return;
    done = true;
    onSdkTimedOut();
  });
}

/// Subscribes to [client.whenUpdated] and emits
/// ProviderEventType.configurationChanged carrying the changed flag names.
///
/// [ProviderEvent.metadata] is empty — the Split Dart SDK does not expose
/// an update `type` field like the JS SDK does. See RESOURCES.md §8.
StreamSubscription<List<String>> attachSplitUpdateHandler(
  SplitClient client,
  StreamController<ProviderEvent> controller,
) {
  return client.whenUpdated().listen((names) {
    controller.add(
      ProviderEvent(
        type: ProviderEventType.configurationChanged,
        flagsChanged: names,
      ),
    );
  });
}
