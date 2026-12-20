import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_service.dart';
import 'driver_status_service.dart';

enum AppMode { normal, driver }

/// The account's approved role is a capability; mode is a UI preference.
/// Driver approval continues to be enforced by the existing backend policies.
class AppModeService extends ChangeNotifier {
  AppModeService({required this.client});

  static AppModeService? _instance;
  static AppModeService get instance =>
      _instance ??= AppModeService(client: Supabase.instance.client);
  static AppMode get currentMode => modeFor(Supabase.instance.client);
  static const metadataKey = 'khidma_mode';
  static const normalMessage = 'Switch to Normal mode to book a service.';
  static const driverMessage = 'Switch to Job mode to take or manage jobs.';

  final SupabaseClient client;
  String? _userId;
  int _role = 1;
  bool _ready = false;
  bool _switching = false;
  Future<void>? _loading;
  String? _loadingUserId;

  Stream<AuthState> get authEvents => client.auth.onAuthStateChange;

  bool get ready => _ready;
  bool get switching => _switching;
  bool get canDrive =>
      _ready && _role == 2 && client.auth.currentUser?.id == _userId;
  int get role => _role;
  AppMode get mode => canDrive ? modeFor(client) : AppMode.normal;
  bool get isDriverMode => mode == AppMode.driver;

  static AppMode modeFor(SupabaseClient client) =>
      client.auth.currentUser?.userMetadata?[metadataKey] == 'driver'
      ? AppMode.driver
      : AppMode.normal;

  Future<void> load() {
    final id = client.auth.currentUser?.id;
    if (_loading != null && _loadingUserId == id) return _loading!;
    _loadingUserId = id;
    late Future<void> task;
    task = _load().whenComplete(() {
      if (identical(_loading, task)) _loading = null;
    });
    _loading = task;
    return task;
  }

  Future<void> _load() async {
    final id = client.auth.currentUser?.id;
    if (_userId != id) {
      _userId = id;
      _role = 1;
      _ready = false;
      notifyListeners();
    }
    if (id == null) {
      _ready = false;
      notifyListeners();
      return;
    }
    final role = await AuthService(client: client)
        .getCurrentUserRole(strict: true);
    if (client.auth.currentUser?.id != id) return;
    if (role != 2 && modeFor(client) == AppMode.driver) {
      await client.auth.updateUser(
        UserAttributes(data: {metadataKey: 'normal'}),
      );
    }
    // An existing driver first entering Normal mode must stop receiving offers.
    if (role == 2 && modeFor(client) == AppMode.normal) {
      await DriverStatusService(client: client).setActive(false);
    }
    if (client.auth.currentUser?.id != id) return;
    _role = role;
    _ready = true;
    notifyListeners();
  }

  Future<void> switchTo(AppMode next) async {
    if (_switching) return;
    final id = client.auth.currentUser?.id;
    if (id == null) throw const AppModeException('Please sign in again.');
    _switching = true;
    notifyListeners();
    try {
      // Do not trust editable user metadata to grant driver approval.
      final role = await AuthService(client: client)
          .getCurrentUserRole(strict: true);
      if (next == AppMode.driver && role != 2) {
        throw const AppModeException(
          'Driver approval is required. Apply from Profile using this account.',
        );
      }
      if (client.auth.currentUser?.id != id) {
        throw const AppModeException('Your session changed. Please try again.');
      }
      if (next == AppMode.normal) {
        await DriverStatusService(client: client).setActive(false);
      }
      await client.auth.updateUser(
        UserAttributes(data: {metadataKey: next.name}),
      );
      if (client.auth.currentUser?.id != id) return;
      _userId = id;
      _role = role;
      _ready = true;
    } finally {
      _switching = false;
      notifyListeners();
    }
  }
}

class AppModeException implements Exception {
  const AppModeException(this.message);
  final String message;
}
