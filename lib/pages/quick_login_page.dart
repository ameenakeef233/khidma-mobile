import 'package:flutter/material.dart';

import '../navigation/main_navigation.dart';
import '../services/auth_service.dart';
import '../services/quick_login_config.dart';
import '../widgets/auth_ui.dart';
import '../widgets/khidma_design.dart';

class QuickLoginPage extends StatefulWidget {
  const QuickLoginPage({super.key, this.authService, this.onAuthenticated});
  final AuthService? authService;
  final VoidCallback? onAuthenticated;
  @override
  State<QuickLoginPage> createState() => _QuickLoginPageState();
}

class _QuickLoginPageState extends State<QuickLoginPage> {
  late final _auth = widget.authService ?? AuthService();
  String? _loading, _error;
  Future<void> _signIn(QuickLoginAccount account) async {
    if (!QuickLoginConfig.enabled || !account.configured || _loading != null) {
      return;
    }
    setState(() {
      _loading = account.label;
      _error = null;
    });
    try {
      await _auth.login(
        email: await QuickLoginConfig.emailFor(account),
        password: account.password,
      );
      if (!mounted) return;
      if (widget.onAuthenticated != null) {
        widget.onAuthenticated!();
      } else {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const MainNavigation()),
          (_) => false,
        );
      }
    } catch (error) {
      if (mounted) setState(() => _error = authErrorMessage(error));
    } finally {
      if (mounted) setState(() => _loading = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!QuickLoginConfig.enabled) {
      return const Scaffold(
        body: Center(
          child: Text('Testing access is unavailable in this build.'),
        ),
      );
    }
    return PopScope(
      canPop: _loading == null,
      child: AuthLayout(
        title: 'Testing access.',
        subtitle: 'Choose an account to test KHIDMA.',
        onBack: () => Navigator.pop(context),
        backEnabled: _loading == null,
        children: [
          if (_error != null) AuthMessage(_error!),
          AuthPanel(
            child: Column(
              children: [
                for (var i = 0; i < QuickLoginConfig.accounts.length; i++) ...[
                  if (i > 0) const Divider(height: 20),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(
                      backgroundColor: context.khidma.softGreen,
                      foregroundColor: context.khidma.ink,
                      child: Text(
                        QuickLoginConfig.accounts[i].label.substring(0, 1),
                      ),
                    ),
                    title: Text(
                      QuickLoginConfig.accounts[i].label,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      QuickLoginConfig.accounts[i].configured
                          ? 'Demo account'
                          : 'Not configured',
                    ),
                    trailing: _loading == QuickLoginConfig.accounts[i].label
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.arrow_forward_rounded, size: 20),
                    enabled:
                        _loading == null &&
                        QuickLoginConfig.accounts[i].configured,
                    onTap: () => _signIn(QuickLoginConfig.accounts[i]),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 18),
          Text(
            'Demo accounts are only available in testing builds.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              height: 1.5,
              color: context.khidma.mutedInk,
            ),
          ),
        ],
      ),
    );
  }
}
