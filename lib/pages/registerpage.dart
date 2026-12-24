import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../navigation/main_navigation.dart';
import '../services/auth_service.dart';
import '../services/google_auth_service.dart';
import '../widgets/auth_ui.dart';
import '../widgets/khidma_design.dart';
import 'loginpage.dart';

class RegisterPage extends StatefulWidget {
  const RegisterPage({
    super.key,
    this.authService,
    this.googleService,
    this.onAuthenticated,
  });
  final AuthService? authService;
  final GoogleAuthService? googleService;
  final VoidCallback? onAuthenticated;
  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  late final _auth = widget.authService ?? AuthService();
  late final _google = widget.googleService ?? GoogleAuthService();
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController(),
      _email = TextEditingController(),
      _password = TextEditingController(),
      _confirmation = TextEditingController();
  bool _emailBusy = false,
      _googleBusy = false,
      _showPassword = false,
      _showConfirmation = false,
      _submitted = false;
  String? _error, _checkEmail;
  bool get _busy => _emailBusy || _googleBusy;

  void _goHome() {
    if (widget.onAuthenticated != null) {
      widget.onAuthenticated!();
      return;
    }
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const MainNavigation()),
      (_) => false,
    );
  }

  void _backToLogin() {
    if (Navigator.of(context).canPop()) {
      Navigator.pop(context, _checkEmail);
    } else {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const LoginPage()),
      );
    }
  }

  Future<void> _register() async {
    if (_busy) return;
    setState(() {
      _submitted = true;
      _error = null;
    });
    if (!_form.currentState!.validate()) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _emailBusy = true);
    try {
      final signedIn = await _auth.register(
        name: _name.text.trim(),
        email: _email.text.trim(),
        password: _password.text,
      );
      if (!mounted) return;
      if (signedIn) {
        TextInput.finishAutofillContext();
        _goHome();
      } else {
        setState(() => _checkEmail = _email.text.trim());
      }
    } catch (error) {
      if (mounted) setState(() => _error = authErrorMessage(error));
    } finally {
      if (mounted) setState(() => _emailBusy = false);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_checkEmail != null) {
      return AuthLayout(
        title: 'Check your email.',
        subtitle: 'One last step to get started.',
        onBack: _backToLogin,
        children: [
          AuthPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: CircleAvatar(
                    radius: 30,
                    backgroundColor: context.khidma.softGreen,
                    child: Icon(
                      Icons.mark_email_unread_outlined,
                      size: 28,
                      color: context.khidma.primary,
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                Text(
                  _checkEmail!,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Open the verification link in your inbox, then sign in to continue.',
                  style: TextStyle(height: 1.5, color: context.khidma.mutedInk),
                ),
                const SizedBox(height: 24),
                AuthSubmit(label: 'Back to sign in', onPressed: _backToLogin),
              ],
            ),
          ),
        ],
      );
    }
    return AuthLayout(
      title: 'Join KHIDMA.',
      subtitle: 'Rides, deliveries and campus finds. All in one place.',
      onBack: _backToLogin,
      backEnabled: !_busy,
      children: [
        AuthPanel(
          child: AutofillGroup(
            child: Form(
              key: _form,
              autovalidateMode: _submitted
                  ? AutovalidateMode.onUserInteraction
                  : AutovalidateMode.disabled,
              onChanged: () {
                if (_error != null) setState(() => _error = null);
              },
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  GoogleAuthButton(
                    auth: _auth,
                    google: _google,
                    disabled: _emailBusy,
                    isEmailBusy: () => _emailBusy,
                    onAuthenticated: _goHome,
                    onBusyChanged: (v) {
                      if (mounted) setState(() => _googleBusy = v);
                    },
                    onError: (v) {
                      if (mounted) setState(() => _error = v);
                    },
                  ),
                  const AuthDivider(),
                  TextFormField(
                    controller: _name,
                    enabled: !_busy,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.name],
                    decoration: authInput(
                      context,
                      'Name',
                      Icons.person_outline_rounded,
                    ),
                    validator: (v) => v?.trim().isNotEmpty == true
                        ? null
                        : 'Enter your name.',
                  ),
                  const SizedBox(height: KhidmaLayout.itemGap),
                  TextFormField(
                    controller: _email,
                    enabled: !_busy,
                    keyboardType: TextInputType.emailAddress,
                    autocorrect: false,
                    textCapitalization: TextCapitalization.none,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.email],
                    decoration: authInput(
                      context,
                      'Email',
                      Icons.mail_outline_rounded,
                    ),
                    validator: (v) {
                      if (v?.trim().isNotEmpty != true) {
                        return 'Enter your email address.';
                      }
                      return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                              .hasMatch(v!.trim())
                          ? null
                          : 'Enter a valid email address.';
                    },
                  ),
                  const SizedBox(height: KhidmaLayout.itemGap),
                  TextFormField(
                    controller: _password,
                    enabled: !_busy,
                    obscureText: !_showPassword,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.newPassword],
                    decoration: authInput(
                      context,
                      'Password',
                      Icons.lock_outline_rounded,
                      helper: 'At least 6 characters',
                      suffix: IconButton(
                        tooltip: _showPassword
                            ? 'Hide password'
                            : 'Show password',
                        onPressed: _busy
                            ? null
                            : () => setState(
                                () => _showPassword = !_showPassword,
                              ),
                        icon: Icon(
                          _showPassword
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                          size: 21,
                        ),
                      ),
                    ),
                    validator: (v) => (v?.length ?? 0) >= 6
                        ? null
                        : 'Use at least 6 characters.',
                  ),
                  const SizedBox(height: KhidmaLayout.itemGap),
                  TextFormField(
                    controller: _confirmation,
                    enabled: !_busy,
                    obscureText: !_showConfirmation,
                    textInputAction: TextInputAction.done,
                    onFieldSubmitted: (_) => _register(),
                    decoration: authInput(
                      context,
                      'Confirm password',
                      Icons.lock_outline_rounded,
                      suffix: IconButton(
                        tooltip: _showConfirmation
                            ? 'Hide confirmation'
                            : 'Show confirmation',
                        onPressed: _busy
                            ? null
                            : () => setState(
                                () => _showConfirmation = !_showConfirmation,
                              ),
                        icon: Icon(
                          _showConfirmation
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                          size: 21,
                        ),
                      ),
                    ),
                    validator: (v) {
                      if (v?.isNotEmpty != true) {
                        return 'Confirm your password.';
                      }
                      return v == _password.text
                          ? null
                          : 'Passwords don’t match.';
                    },
                  ),
                  const SizedBox(height: 24),
                  if (_error != null) AuthMessage(_error!),
                  AuthSubmit(
                    label: _emailBusy ? 'Creating account…' : 'Create account',
                    busy: _emailBusy,
                    onPressed: _busy ? null : _register,
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 20),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'Already a member?',
              style: TextStyle(color: context.khidma.mutedInk),
            ),
            TextButton(
              onPressed: _busy ? null : _backToLogin,
              child: const Text('Sign in'),
            ),
          ],
        ),
      ],
    );
  }
}
