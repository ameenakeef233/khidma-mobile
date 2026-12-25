import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:shared_preferences/shared_preferences.dart';

/// Local demo accounts are available in debug or explicitly opted-in demo builds.
class QuickLoginConfig {
  static const demoBuild = bool.fromEnvironment('KHIDMA_DEMO_BUILD');
  static const enabled =
      (kDebugMode || demoBuild) &&
      bool.fromEnvironment('KHIDMA_QUICK_LOGIN_ENABLED');
  static const accounts = enabled ? _demoAccounts : <QuickLoginAccount>[];
  static const _demoAccounts = <QuickLoginAccount>[
    QuickLoginAccount(
      'Amin',
      String.fromEnvironment('KHIDMA_DRIVER1_EMAIL'),
      String.fromEnvironment('KHIDMA_DRIVER1_PASSWORD'),
      userId: String.fromEnvironment('KHIDMA_DRIVER1_USER_ID'),
    ),
    QuickLoginAccount(
      'Akif',
      String.fromEnvironment('KHIDMA_USER1_EMAIL'),
      String.fromEnvironment('KHIDMA_USER1_PASSWORD'),
      userId: String.fromEnvironment('KHIDMA_USER1_USER_ID'),
    ),
    QuickLoginAccount(
      'Arep',
      String.fromEnvironment('KHIDMA_USER2_EMAIL'),
      String.fromEnvironment('KHIDMA_USER2_PASSWORD'),
      userId: String.fromEnvironment('KHIDMA_USER2_USER_ID'),
    ),
    QuickLoginAccount(
      'Nini',
      String.fromEnvironment('KHIDMA_USER3_EMAIL'),
      String.fromEnvironment('KHIDMA_USER3_PASSWORD'),
      userId: String.fromEnvironment('KHIDMA_USER3_USER_ID'),
    ),
    QuickLoginAccount(
      'Ain',
      String.fromEnvironment('KHIDMA_USER4_EMAIL'),
      String.fromEnvironment('KHIDMA_USER4_PASSWORD'),
      userId: String.fromEnvironment('KHIDMA_USER4_USER_ID'),
    ),
    QuickLoginAccount(
      'Arin',
      String.fromEnvironment('KHIDMA_USER5_EMAIL'),
      String.fromEnvironment('KHIDMA_USER5_PASSWORD'),
      userId: String.fromEnvironment('KHIDMA_USER5_USER_ID'),
    ),
  ];

  static Future<void> rememberEmail(String userId, String email) async {
    if (!enabled || !_demoAccounts.any((account) => account.userId == userId)) {
      return;
    }
    try {
      await (await SharedPreferences.getInstance()).setString(
        'khidma.demo.email.$userId',
        email,
      );
    } catch (_) {
      /* Demo convenience must not block a normal sign-in. */
    }
  }

  static Future<String> emailFor(QuickLoginAccount account) async {
    if (!enabled || account.userId.isEmpty) return account.email;
    try {
      final preferences = await SharedPreferences.getInstance();
      final cached = preferences.getString(
        'khidma.demo.email.${account.userId}',
      );
      if (cached != null &&
          RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(cached)) {
        final demoAlias = RegExp(
          r'^(user|driver)[0-9]+@khidma\.com$',
          caseSensitive: false,
        );
        if (demoAlias.hasMatch(cached) && !demoAlias.hasMatch(account.email)) {
          await preferences.setString(
            'khidma.demo.email.${account.userId}',
            account.email,
          );
          return account.email;
        }
        return cached;
      }
    } catch (_) {
      /* Fall back to the local build configuration. */
    }
    return account.email;
  }
}

class QuickLoginAccount {
  const QuickLoginAccount(
    this.label,
    this.email,
    this.password, {
    this.userId = '',
  });
  final String label;
  final String email;
  final String password;
  final String userId;
  bool get configured => email.isNotEmpty && password.isNotEmpty;
}
