import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/auth_service.dart';
import '../services/google_auth_service.dart';
import 'khidma_design.dart';

class AuthLayout extends StatelessWidget {
  const AuthLayout({
    super.key,
    required this.title,
    required this.subtitle,
    required this.children,
    this.onBack,
    this.backEnabled = true,
  });
  final String title, subtitle;
  final List<Widget> children;
  final VoidCallback? onBack;
  final bool backEnabled;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.khidma.background,
    body: SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(
            KhidmaLayout.pageInset,
            16,
            KhidmaLayout.pageInset,
            28,
          ),
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: context.khidma.actionSurface,
                          borderRadius: BorderRadius.circular(13),
                        ),
                        alignment: Alignment.center,
                        child: const Text(
                          'K',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'KHIDMA',
                          style: TextStyle(
                            fontSize: 17,
                            letterSpacing: 2.5,
                            fontWeight: FontWeight.w800,
                            color: context.khidma.ink,
                          ),
                        ),
                      ),
                      if (onBack != null)
                        IconButton(
                          onPressed: backEnabled ? onBack : null,
                          tooltip: 'Back to sign in',
                          icon: const Icon(Icons.close_rounded),
                        ),
                    ],
                  ),
                  SizedBox(height: constraints.maxHeight < 600 ? 24 : 40),
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 34,
                      fontWeight: FontWeight.w800,
                      height: 1.12,
                      letterSpacing: -1.2,
                      color: context.khidma.ink,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 15,
                      height: 1.5,
                      color: context.khidma.mutedInk,
                    ),
                  ),
                  const SizedBox(height: 28),
                  ...children,
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class AuthPanel extends StatelessWidget {
  const AuthPanel({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: context.khidma.card,
      borderRadius: BorderRadius.circular(24),
      border: Border.all(color: context.khidma.ink.withValues(alpha: .07)),
    ),
    child: Material(type: MaterialType.transparency, child: child),
  );
}

InputDecoration authInput(
  BuildContext context,
  String label,
  IconData icon, {
  Widget? suffix,
  String? helper,
}) => InputDecoration(
  labelText: label,
  prefixIcon: Icon(icon, size: 21, color: context.khidma.mutedInk),
  suffixIcon: suffix,
  helperText: helper,
  errorMaxLines: 3,
  filled: true,
  fillColor: context.khidma.background,
  border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
  enabledBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(16),
    borderSide: BorderSide(color: context.khidma.ink.withValues(alpha: .1)),
  ),
);

class AuthDivider extends StatelessWidget {
  const AuthDivider({super.key});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 20),
    child: Row(
      children: [
        const Expanded(child: Divider()),
        Flexible(
          flex: 4,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Text(
              'or use email',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: context.khidma.mutedInk),
            ),
          ),
        ),
        const Expanded(child: Divider()),
      ],
    ),
  );
}

class AuthMessage extends StatelessWidget {
  const AuthMessage(this.message, {super.key, this.isError = true});
  final String message;
  final bool isError;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final ink = isError ? colors.onErrorContainer : context.khidma.ink;
    return Semantics(
      liveRegion: true,
      child: Container(
        margin: const EdgeInsets.only(bottom: 18),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isError ? colors.errorContainer : context.khidma.softGreen,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              isError
                  ? Icons.info_outline_rounded
                  : Icons.mark_email_read_outlined,
              color: ink,
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: TextStyle(color: ink, height: 1.4, fontSize: 13),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class AuthSubmit extends StatelessWidget {
  const AuthSubmit({
    super.key,
    required this.label,
    required this.onPressed,
    this.busy = false,
  });
  final String label;
  final VoidCallback? onPressed;
  final bool busy;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: ElevatedButton(
      onPressed: onPressed,
      style: ElevatedButton.styleFrom(
        backgroundColor: context.khidma.dark
            ? context.khidma.primary
            : context.khidma.actionSurface,
        foregroundColor: context.khidma.dark ? KhidmaColors.ink : Colors.white,
        side: BorderSide.none,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (busy) ...[
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: context.khidma.dark ? KhidmaColors.ink : Colors.white,
              ),
            ),
            const SizedBox(width: 12),
          ],
          Flexible(child: Text(label, textAlign: TextAlign.center)),
          if (!busy) ...[
            const SizedBox(width: 10),
            const Icon(Icons.arrow_forward_rounded, size: 18),
          ],
        ],
      ),
    ),
  );
}

String authErrorMessage(Object error) {
  if (error is! AuthServiceException) {
    return 'Couldn’t connect. Check your connection and try again.';
  }
  final message = error.message.toLowerCase();
  if (message.contains('invalid login credentials')) {
    return 'That email and password don’t match. Please try again.';
  }
  if (message.contains('email not confirmed')) {
    return 'Verify your email address before signing in.';
  }
  if (message.contains('already registered')) {
    return 'An account already uses this email. Sign in instead.';
  }
  return error.message;
}

class GoogleAuthButton extends StatefulWidget {
  const GoogleAuthButton({
    super.key,
    required this.auth,
    required this.google,
    required this.onAuthenticated,
    required this.onBusyChanged,
    required this.onError,
    required this.isEmailBusy,
    this.disabled = false,
  });
  final AuthService auth;
  final GoogleAuthService google;
  final VoidCallback onAuthenticated;
  final ValueChanged<bool> onBusyChanged;
  final ValueChanged<String?> onError;
  final bool disabled;
  final ValueGetter<bool> isEmailBusy;
  @override
  State<GoogleAuthButton> createState() => _GoogleAuthButtonState();
}

class _GoogleAuthButtonState extends State<GoogleAuthButton>
    with WidgetsBindingObserver {
  StreamSubscription<AuthState>? _changes;
  bool _opening = false, _finishing = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _changes = widget.google.client.auth.onAuthStateChange.listen(
      (event) {
        if (event.event == AuthChangeEvent.signedIn &&
            event.session != null &&
            !widget.isEmailBusy() &&
            mounted &&
            ModalRoute.of(context)?.isCurrent == true) {
          unawaited(_finish());
        }
      },
      onError: (Object _) {
        if (mounted && !widget.disabled) {
          _loading(false);
          widget.onError('Couldn’t finish Google sign-in. Please try again.');
        }
      },
    );
  }

  void _loading(bool value) {
    if (!mounted) return;
    setState(() => _opening = value);
    widget.onBusyChanged(value || _finishing);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_finishing) _loading(false);
  }

  Future<void> _start() async {
    if (_opening || _finishing || widget.disabled) return;
    widget.onError(null);
    _loading(true);
    try {
      await widget.google.start();
    } catch (error) {
      if (mounted) {
        _loading(false);
        widget.onError(authErrorMessage(error));
      }
    }
  }

  Future<void> _finish() async {
    if (_finishing) return;
    _finishing = true;
    _loading(true);
    try {
      await widget.auth.prepareSession();
      if (mounted) widget.onAuthenticated();
    } catch (error) {
      if (mounted) widget.onError(authErrorMessage(error));
    } finally {
      _finishing = false;
      _loading(false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _changes?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: OutlinedButton(
      onPressed: widget.disabled || _opening || _finishing ? null : _start,
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        foregroundColor: context.khidma.ink,
        side: BorderSide(color: context.khidma.ink.withValues(alpha: .16)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (_opening || _finishing)
            const SizedBox(
              width: 19,
              height: 19,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else
            Image.asset(
              'assets/images/google_g.png',
              width: 19,
              height: 19,
              excludeFromSemantics: true,
            ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              _opening || _finishing
                  ? 'Connecting to Google…'
                  : 'Continue with Google',
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    ),
  );
}
