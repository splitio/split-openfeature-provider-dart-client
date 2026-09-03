import 'package:splitio_client_side/splitio_client_side.dart';

import 'fake_split_client.dart';

/// Test double for [SplitFactory]. Returns cached [FakeSplitClient] per key
/// (matching real SplitFactory behavior); records destroy() calls.
class FakeSplitFactory implements SplitFactory {
  FakeSplitFactory({String defaultKey = '__default__'})
      : _defaultKey = defaultKey;

  final String _defaultKey;
  final Map<String, FakeSplitClient> clientsByKey = {};
  int destroyCallCount = 0;

  /// The client returned for the default (no-arg) [client] call — created
  /// eagerly the first time [client] is invoked without a key.
  FakeSplitClient get defaultClient => clientsByKey[_defaultKey]!;

  @override
  SplitClient client([Object? key]) {
    final String k;
    if (key == null) {
      k = _defaultKey;
    } else if (key is String) {
      k = key;
    } else if (key is Key) {
      k = key.matchingKey;
    } else {
      throw ArgumentError.value(key, 'key', 'must be String or Key');
    }
    return clientsByKey.putIfAbsent(k, FakeSplitClient.new);
  }

  @override
  Future<void> destroy() async {
    destroyCallCount++;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      super.noSuchMethod(invocation);
}
