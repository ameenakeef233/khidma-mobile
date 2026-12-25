import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/google_auth_service.dart';
import '../services/email_preferences_service.dart';
import '../services/auth_service.dart';
import '../widgets/khidma_design.dart';

class AccountSettingsPage extends StatefulWidget {
  const AccountSettingsPage({super.key, this.googleService, this.emailService});
  final GoogleAuthService? googleService;
  final EmailPreferencesService? emailService;
  @override
  State<AccountSettingsPage> createState() => _AccountSettingsPageState();
}

class _AccountSettingsPageState extends State<AccountSettingsPage> {
  late final google = widget.googleService ?? GoogleAuthService();
  late final emails = widget.emailService ?? EmailPreferencesService();
  late Future<EmailPreferences> loading = emails.load();
  StreamSubscription<AuthState>? auth;
  bool saving = false, linking = false;
  bool syncingEmail = false, emailSyncFailed = false;
  String? error;
  @override
  void initState() {
    super.initState();
    auth = google.client.auth.onAuthStateChange.listen(
      (state) {
        if (mounted) setState(() {});
        if (state.event == AuthChangeEvent.signedIn ||
            state.event == AuthChangeEvent.userUpdated) {
          unawaited(syncEmail());
        }
      },
      onError: (Object _) {
        if (mounted) {
          setState(
            () => error = 'Google could not be linked. Your existing sign-in is unchanged.',
          );
        }
      },
    );
    if (google.linkedEmail != null) unawaited(syncEmail());
  }

  Future<void> syncEmail() async {
    if (syncingEmail || google.linkedEmail == null || !mounted) return;
    setState(() {
      syncingEmail = true;
      emailSyncFailed = false;
      error = null;
    });
    try {
      await AuthService(client: google.client).synchronizeGoogleEmail();
      if (mounted) setState(() => loading = emails.load());
    } catch (failure) {
      if (mounted) {
        setState(() {
          emailSyncFailed = true;
          error = failure is AuthServiceException
              ? failure.message
              : 'Couldn’t update your account email. Please try again.';
        });
      }
    } finally {
      if (mounted) setState(() => syncingEmail = false);
    }
  }

  @override
  void dispose() {
    auth?.cancel();
    super.dispose();
  }

  Future<void> link() async {
    setState(() {
      linking = true;
      error = null;
    });
    try {
      await google.start(link: true);
    } on AuthServiceException catch (e) {
      if (mounted) setState(() => error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => error = 'Couldn’t open Google. Please try again.');
      }
    } finally {
      if (mounted) setState(() => linking = false);
    }
  }

  Future<void> update(Map<String, dynamic> values) async {
    if (saving) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      final next = await emails.save(values);
      if (mounted) setState(() => loading = Future.value(next));
    } catch (_) {
      if (mounted) {
        setState(
          () => error = 'Couldn’t save your email settings. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      centerTitle: true,
      title: const Text('Account & notifications'),
    ),
    body: ListView(
      padding: KhidmaLayout.pagePadding,
      children: [
        const Text('Connected accounts', style: KhidmaLayout.sectionTitle),
        const SizedBox(height: 12),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.account_circle_outlined),
          title: const Text('Google'),
          subtitle: Text(
            google.linkedEmail ??
                'Link Google to sign in and use its email for KHIDMA',
          ),
          trailing: google.linkedEmail != null
              ? const Icon(Icons.check_circle_outline)
              : null,
        ),
        if (google.linkedEmail == null)
          OutlinedButton(
            onPressed: linking ? null : link,
            child: Text(linking ? 'Opening Google…' : 'Link Google account'),
          ),
        if (syncingEmail) const Text('Updating your account email…'),
        if (emailSyncFailed)
          TextButton(
            onPressed: syncEmail,
            child: const Text('Retry email update'),
          ),
        const Padding(
          padding: EdgeInsets.only(top: 8),
          child: Text(
            'After linking, your Google email is used for KHIDMA and important updates. Your bookings, chats and profile stay on this account.',
          ),
        ),
        const Divider(height: 40),
        const Text('Email notifications', style: KhidmaLayout.sectionTitle),
        const SizedBox(height: 12),
        FutureBuilder<EmailPreferences>(
          future: loading,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return TextButton(
                onPressed: () => setState(() => loading = emails.load()),
                child: const Text('Couldn’t load email settings. Retry'),
              );
            }
            final settings = snapshot.data;
            if (settings == null) {
              return const Center(child: CircularProgressIndicator());
            }
            Widget toggle(
              String title,
              String subtitle,
              bool value,
              Map<String, dynamic> Function(bool) change, {
              bool master = false,
            }) => SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: Text(title),
              subtitle: Text(subtitle),
              value: value,
              onChanged: saving || (!master && !settings.enabled)
                  ? null
                  : (value) => update(change(value)),
            );
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  settings.demoAddress
                      ? 'This demo address cannot receive email. Link Google to receive important updates at your real email.'
                      : settings.email == null
                      ? 'Verify your account email to receive notifications.'
                      : 'Send important updates to ${settings.email}',
                ),
                if (!settings.deliveryReady)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      'Email delivery is being set up. Your preferences will be saved for when it is available.',
                    ),
                  ),
                toggle(
                  'Email notifications',
                  'Important KHIDMA updates by email',
                  settings.enabled,
                  (v) => settings.parameters(enabled: v),
                  master: true,
                ),
                toggle(
                  'Booking & order updates',
                  'Confirmations, cancellations and completed services',
                  settings.bookings,
                  (v) => settings.parameters(bookings: v),
                ),
                toggle(
                  'Payment confirmations',
                  'Recorded payments and receipt updates',
                  settings.payments,
                  (v) => settings.parameters(payments: v),
                ),
                toggle(
                  'Carpool reminders',
                  'A reminder before your ride departs',
                  settings.reminders,
                  (v) => settings.parameters(reminders: v),
                ),
                toggle(
                  'Account updates',
                  'Driver application decisions',
                  settings.account,
                  (v) => settings.parameters(account: v),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Chat messages stay in the app. Turning off these emails does not turn off in-app notifications or sign-in and password-reset emails.',
                ),
              ],
            );
          },
        ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
      ],
    ),
  );
}
