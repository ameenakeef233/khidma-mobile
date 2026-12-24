import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../navigation/main_navigation.dart';
import 'loginpage.dart';

class SessionBootstrapPage extends StatefulWidget {
  const SessionBootstrapPage({
    super.key,
    this.authService,
    this.homeBuilder,
    this.loginBuilder,
  });
  final AuthService? authService;
  final WidgetBuilder? homeBuilder;
  final WidgetBuilder? loginBuilder;
  @override
  State<SessionBootstrapPage> createState() => _SessionBootstrapPageState();
}

class _SessionBootstrapPageState extends State<SessionBootstrapPage> {
  late final auth = widget.authService ?? AuthService();
  late Future<bool> ready = _restore();

  Future<bool> _restore() async {
    try {
      return await auth.restoreSession();
    } catch (_) {
      // The SDK clears a revoked/invalid refresh token, but keeps the saved
      // session when the network is unavailable. Only the former needs login.
      if (!auth.hasSession) return false;
      rethrow;
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(
    future: ready,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return Scaffold(
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Couldn’t reconnect. Your account is still saved. Please try again.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: () => setState(() {
                      ready = _restore();
                    }),
                    child: const Text('Retry'),
                  ),
                  TextButton(
                    onPressed: () async {
                      await auth.endSession();
                      if (context.mounted) {
                        Navigator.of(context).pushAndRemoveUntil(
                          MaterialPageRoute(
                            builder: (context) =>
                                widget.loginBuilder?.call(context) ??
                                const LoginPage(),
                          ),
                          (_) => false,
                        );
                      }
                    },
                    child: const Text('Back to sign in'),
                  ),
                ],
              ),
            ),
          ),
        );
      }
      return snapshot.connectionState == ConnectionState.done
          ? snapshot.data == true
                ? widget.homeBuilder?.call(context) ?? const MainNavigation()
                : widget.loginBuilder?.call(context) ?? const LoginPage()
          : const Scaffold(body: Center(child: CircularProgressIndicator()));
    },
  );
}
