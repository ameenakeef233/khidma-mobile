import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:fyptest/services/session_storage.dart';

class DelayedStorage extends LocalStorage {
  final firstWrite = Completer<void>();
  final writes = <String>[];
  String? value;
  bool failFirst = false;
  @override
  Future<void> initialize() async {}
  @override
  Future<bool> hasAccessToken() async => value != null;
  @override
  Future<String?> accessToken() async => value;
  @override
  Future<void> persistSession(String session) async {
    writes.add(session);
    if (writes.length == 1) {
      await firstWrite.future;
      if (failFirst) throw StateError('Temporary device write failure');
    }
    value = session;
  }

  @override
  Future<void> removePersistedSession() async {
    value = null;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'a slow old session save cannot overwrite the latest rotated session',
    () async {
      final device = DelayedStorage();
      final storage = SessionStorage(device);
      final old = storage.persistSession('synthetic-old-session');
      final latest = storage.persistSession('synthetic-refreshed-session');
      await Future<void>.delayed(Duration.zero);
      expect(device.writes, ['synthetic-old-session']);
      device.firstWrite.complete();
      await Future.wait([old, latest]);
      expect(await storage.accessToken(), 'synthetic-refreshed-session');
    },
  );

  test(
    'a queued save cannot restore an account after explicit logout',
    () async {
      final device = DelayedStorage();
      final storage = SessionStorage(device);
      final save = storage.persistSession('synthetic-session');
      final logout = storage.removePersistedSession();
      device.firstWrite.complete();
      await Future.wait([save, logout]);
      expect(await storage.hasAccessToken(), false);
      expect(await storage.accessToken(), isNull);
    },
  );

  test('a failed device save does not prevent later refreshed sessions being saved', () async {
    final device = DelayedStorage()..failFirst = true;
    final storage = SessionStorage(device);
    final failed = storage.persistSession('synthetic-old');
    final failure = expectLater(failed, throwsStateError);
    final latest = storage.persistSession('synthetic-new');
    device.firstWrite.complete();
    await failure;
    await latest;
    expect(await storage.accessToken(), 'synthetic-new');
  });

  test(
    'existing installations keep the same SDK storage key and session format',
    () async {
      const key = 'sb-hxrhegbxpigijevoxydj-auth-token';
      SharedPreferences.setMockInitialValues({
        key: 'synthetic-existing-session',
      });
      final storage = SessionStorage(
        SharedPreferencesLocalStorage(persistSessionKey: key),
      );
      await storage.initialize();
      expect(await storage.accessToken(), 'synthetic-existing-session');
      await storage.persistSession('synthetic-refreshed-session');
      final reopened = SessionStorage(
        SharedPreferencesLocalStorage(persistSessionKey: key),
      );
      await reopened.initialize();
      expect(await reopened.accessToken(), 'synthetic-refreshed-session');
    },
  );
}
