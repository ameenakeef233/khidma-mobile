import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show AuthChangeEvent, AuthState;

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

class _SessionBootstrapPageState extends State<SessionBootstrapPage>
    with WidgetsBindingObserver {
  late final auth = widget.authService ?? AuthService();
  late Future<bool> ready;
  StreamSubscription<AuthState>? _authChanges;
  Timer? _retryTimer;
  bool _restoring = false, _restored = false, _foreground = true;
  bool _reconnectNeeded = false;
  int _attempts = 0;
  static const _retrySeconds = [1, 3, 8, 15, 30];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _foreground =
        WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    ready = _restore();
    _authChanges = auth.authEvents.listen((event) {
      if (event.event == AuthChangeEvent.signedOut && !auth.hasSession) {
        _restored = false;
        _reconnectNeeded = true;
        _retryNow();
      } else if (event.event == AuthChangeEvent.tokenRefreshed ||
          event.event == AuthChangeEvent.signedIn ||
          event.event == AuthChangeEvent.userUpdated) {
        _retryNow();
      }
    }, onError: (Object _) {});
  }

  void _retryNow() {
    if (!mounted ||
        !_foreground ||
        _restoring ||
        _restored ||
        !_reconnectNeeded) {
      return;
    }
    _retryTimer?.cancel();
    setState(() {
      ready = _restore();
    });
  }

  void _scheduleRetry() {
    if (!mounted || !_foreground) return;
    final index = _attempts < _retrySeconds.length
        ? _attempts
        : _retrySeconds.length - 1;
    _attempts++;
    _retryTimer?.cancel();
    _retryTimer = Timer(Duration(seconds: _retrySeconds[index]), _retryNow);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (_foreground) {
      _retryNow();
    } else {
      _retryTimer?.cancel();
    }
  }

  Future<bool> _restore() async {
    _restoring = true;
    try {
      final restored = await auth.restoreSession();
      _restored = restored;
      _reconnectNeeded = false;
      _attempts = 0;
      return restored;
    } catch (_) {
      // The SDK clears a revoked/invalid refresh token, but keeps the saved
      // session when the network is unavailable. Only the former needs login.
      if (!auth.hasSession) {
        _restored = false;
        _reconnectNeeded = false;
        return false;
      }
      _reconnectNeeded = true;
      _scheduleRetry();
      // Keep the recovery screen without leaving a rejected Future between a
      // timer firing and FutureBuilder attaching to the next attempt.
      return false;
    } finally {
      _restoring = false;
    }
  }

  @override
  void dispose() {
    _retryTimer?.cancel();
    _authChanges?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(
    future: ready,
    builder: (context, snapshot) {
      if (snapshot.hasError || _reconnectNeeded) {
        return Scaffold(
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Reconnecting… Your account is still saved. We’ll try again automatically.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _retryNow,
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
                    child: const Text('Switch account'),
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
