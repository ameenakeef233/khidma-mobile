import 'package:supabase_flutter/supabase_flutter.dart';

/// Preserve the SDK's existing storage format/key while applying session writes
/// in event order. A slow older save cannot replace a newly refreshed session.
class SessionStorage extends LocalStorage {
  SessionStorage(this._storage);

  final LocalStorage _storage;
  Future<void> _pending = Future<void>.value();

  Future<void> _enqueue(Future<void> Function() write) {
    final operation = _pending.then((_) => write());
    // Keep the queue usable after a failed device write, while returning the
    // original error to the SDK's persistence error handler.
    _pending = operation.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return operation;
  }

  @override
  Future<void> initialize() => _storage.initialize();

  @override
  Future<bool> hasAccessToken() async {
    await _pending;
    return _storage.hasAccessToken();
  }

  @override
  Future<String?> accessToken() async {
    await _pending;
    return _storage.accessToken();
  }

  @override
  Future<void> persistSession(String persistSessionString) =>
      _enqueue(() => _storage.persistSession(persistSessionString));

  @override
  Future<void> removePersistedSession() =>
      _enqueue(_storage.removePersistedSession);
}
