/// Build-time demo configuration. Production builds omit these defines.
class QuickLoginConfig {
  static const enabled = bool.fromEnvironment('KHIDMA_QUICK_LOGIN_ENABLED');
  static const accounts = <QuickLoginAccount>[
    QuickLoginAccount(
      'Driver 1',
      String.fromEnvironment('KHIDMA_DRIVER1_EMAIL'),
      String.fromEnvironment('KHIDMA_DRIVER1_PASSWORD'),
    ),
    QuickLoginAccount(
      'User 1',
      String.fromEnvironment('KHIDMA_USER1_EMAIL'),
      String.fromEnvironment('KHIDMA_USER1_PASSWORD'),
    ),
    QuickLoginAccount(
      'User 2',
      String.fromEnvironment('KHIDMA_USER2_EMAIL'),
      String.fromEnvironment('KHIDMA_USER2_PASSWORD'),
    ),
    QuickLoginAccount(
      'User 3',
      String.fromEnvironment('KHIDMA_USER3_EMAIL'),
      String.fromEnvironment('KHIDMA_USER3_PASSWORD'),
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
