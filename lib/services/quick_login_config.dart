import 'package:flutter/foundation.dart' show kDebugMode;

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
    ),
    QuickLoginAccount(
      'Akif',
      String.fromEnvironment('KHIDMA_USER1_EMAIL'),
      String.fromEnvironment('KHIDMA_USER1_PASSWORD'),
    ),
    QuickLoginAccount(
      'Arep',
      String.fromEnvironment('KHIDMA_USER2_EMAIL'),
      String.fromEnvironment('KHIDMA_USER2_PASSWORD'),
    ),
    QuickLoginAccount(
      'Nini',
      String.fromEnvironment('KHIDMA_USER3_EMAIL'),
      String.fromEnvironment('KHIDMA_USER3_PASSWORD'),
    ),
    QuickLoginAccount(
      'Ain',
      String.fromEnvironment('KHIDMA_USER4_EMAIL'),
      String.fromEnvironment('KHIDMA_USER4_PASSWORD'),
    ),
    QuickLoginAccount(
      'Arin',
      String.fromEnvironment('KHIDMA_USER5_EMAIL'),
      String.fromEnvironment('KHIDMA_USER5_PASSWORD'),
    ),
  ];
}

class QuickLoginAccount {
  const QuickLoginAccount(this.label, this.email, this.password);
  final String label;
  final String email;
  final String password;
  bool get configured => email.isNotEmpty && password.isNotEmpty;
}
