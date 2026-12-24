import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../navigation/main_navigation.dart';
import '../services/auth_service.dart';
import '../services/google_auth_service.dart';
import '../services/quick_login_config.dart';
import '../widgets/auth_ui.dart';
import '../widgets/khidma_design.dart';
import 'quick_login_page.dart';
import 'registerpage.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({
    super.key,
    this.authService,
    this.googleService,
    this.onAuthenticated,
  });
  final AuthService? authService;
  final GoogleAuthService? googleService;
  final VoidCallback? onAuthenticated;
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  late final _auth = widget.authService ?? AuthService();
  late final _google = widget.googleService ?? GoogleAuthService();
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _emailBusy = false,
      _googleBusy = false,
      _showPassword = false,
      _submitted = false;
  bool get _busy => _emailBusy || _googleBusy;
  String? _error, _notice;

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

  Future<void> _signIn() async {
    if (_busy) return;
    setState(() {
      _submitted = true;
      _error = null;
      _notice = null;
    });
    if (!_form.currentState!.validate()) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _emailBusy = true);
    try {
      await _auth.login(email: _email.text.trim(), password: _password.text);
      if (!mounted) return;
      TextInput.finishAutofillContext();
      _goHome();
    } catch (error) {
      if (mounted) setState(() => _error = authErrorMessage(error));
    } finally {
      if (mounted) setState(() => _emailBusy = false);
    }
  }

  Future<void> _register() async {
    final verifiedEmail = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => RegisterPage(
          authService: _auth,
          googleService: _google,
          onAuthenticated: widget.onAuthenticated,
        ),
      ),
    );
    if (mounted && verifiedEmail != null) {
      setState(() {
        _email.text = verifiedEmail;
        _password.clear();
        _notice = 'Once your email is verified, sign in to continue.';
        _error = null;
      });
    }
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AuthLayout(
    title: 'Welcome back.',
    subtitle: 'Your next ride, delivery or campus find starts here.',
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
                if (_notice != null) AuthMessage(_notice!, isError: false),
                TextFormField(
                  controller: _email,
                  enabled: !_busy,
                  keyboardType: TextInputType.emailAddress,
                  autocorrect: false,
                  textCapitalization: TextCapitalization.none,
                  autofillHints: const [
                    AutofillHints.username,
                    AutofillHints.email,
                  ],
                  textInputAction: TextInputAction.next,
                  decoration: authInput(
                    context,
                    'Email',
                    Icons.mail_outline_rounded,
                  ),
                  validator: (value) {
                    final email = value?.trim() ?? '';
                    if (email.isEmpty) return 'Enter your email address.';
                    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                        .hasMatch(email)) {
                      return 'Enter a valid email address.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: KhidmaLayout.itemGap),
                TextFormField(
                  controller: _password,
                  enabled: !_busy,
                  obscureText: !_showPassword,
                  autofillHints: const [AutofillHints.password],
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: (_) => _signIn(),
                  decoration: authInput(
                    context,
                    'Password',
                    Icons.lock_outline_rounded,
                    suffix: IconButton(
                      tooltip: _showPassword
                          ? 'Hide password'
                          : 'Show password',
                      onPressed: _busy
                          ? null
                          : () =>
                                setState(() => _showPassword = !_showPassword),
                      icon: Icon(
                        _showPassword
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        size: 21,
                      ),
                    ),
                  ),
                  validator: (value) =>
                      value?.isEmpty != false ? 'Enter your password.' : null,
                ),
                const SizedBox(height: 24),
                if (_error != null) AuthMessage(_error!),
                AuthSubmit(
                  label: _emailBusy ? 'Signing in…' : 'Sign in',
                  busy: _emailBusy,
                  onPressed: _busy ? null : _signIn,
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
            'New to KHIDMA?',
            style: TextStyle(color: context.khidma.mutedInk),
          ),
          TextButton(
            onPressed: _busy ? null : _register,
            child: const Text('Create account'),
          ),
        ],
      ),
      if (QuickLoginConfig.enabled) ...[
        const SizedBox(height: 24),
        Center(
          child: TextButton.icon(
            style: TextButton.styleFrom(
              foregroundColor: context.khidma.mutedInk,
            ),
            onPressed: _busy
                ? null
                : () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => QuickLoginPage(
                        authService: _auth,
                        onAuthenticated: _goHome,
                      ),
                    ),
                  ),
            icon: const Icon(Icons.science_outlined, size: 17),
            label: const Text('Testing access'),
          ),
        ),
      ],
    ],
  );
}
