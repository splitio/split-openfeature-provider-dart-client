import 'package:splitio_client_side/splitio_client_side.dart';

import 'fake_split_client.dart';

/// Test double for [SplitFactory]. Returns cached [FakeSplitClient] per key
/// (matching real SplitFactory behavior); records destroy() calls.
///
/// Like the SDK, a [Key] without a bucketing key shares the client of its
/// matching key; a [Key] with one is cached under `'matchingKey#bucketingKey'`.
class FakeSplitFactory implements SplitFactory {
  FakeSplitFactory({this.defaultKey = '__default__'});

  final String defaultKey;
  final Map<String, FakeSplitClient> clientsByKey = {};

  /// Every key passed to [client], in call order (null for the no-arg call).
  final List<Object?> requestedKeys = [];
  int destroyCallCount = 0;

  /// The client returned for the default (no-arg) [client] call — created
  /// eagerly the first time [client] is invoked without a key.
  FakeSplitClient get defaultClient => clientsByKey[defaultKey]!;

  @override
  SplitClient client([Object? key]) {
    requestedKeys.add(key);
    final String k;
    if (key == null) {
      k = defaultKey;
    } else if (key is String) {
      k = key;
    } else if (key is Key) {
      final bucketingKey = key.bucketingKey;
      k = bucketingKey == null
          ? key.matchingKey
          : '${key.matchingKey}#$bucketingKey';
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
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
