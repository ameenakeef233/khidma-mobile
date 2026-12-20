import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show AuthState, AuthChangeEvent;

import '../services/app_mode_service.dart';
import 'app_overlay.dart';
import 'khidma_design.dart';

const driverModeColor = KhidmaColors.primary;

/// Outside the Navigator, so the switch remains available on pushed pages.
class AppModeHost extends StatefulWidget {
  const AppModeHost({super.key, required this.child, this.service});
  final Widget child;
  final AppModeService? service;

  @override
  State<AppModeHost> createState() => _AppModeHostState();
}

class _AppModeHostState extends State<AppModeHost> with WidgetsBindingObserver {
  late final _mode = widget.service ?? AppModeService.instance;
  StreamSubscription<AuthState>? _auth;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    _auth = _mode.authEvents.listen((event) {
      if (!(event.event == AuthChangeEvent.userUpdated && _mode.switching)) {
        _load();
      }
    }, onError: (Object _) {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  Future<void> _load() async {
    try {
      await _mode.load();
    } catch (_) {
      // MainNavigation supplies a visible retry when the profile cannot load.
    }
  }

  Future<void> _switch(AppMode next) async {
    try {
      await _mode.switchTo(next);
      if (!mounted) return;
      AppOverlay.hideAlert();
      FocusManager.instance.primaryFocus?.unfocus();
      appNavigatorKey.currentState?.popUntil((route) => route.isFirst);
    } on AppModeException catch (error) {
      AppOverlay.error('Unable to switch mode', error.message);
    } catch (_) {
      AppOverlay.error(
        'Unable to switch mode',
        'Check your connection and try again. Your current mode is still available.',
      );
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _auth?.cancel();
    super.dispose();
  }

  Future<void> _openAccount({VoidCallback? onProfile}) async {
    final navigatorContext = appNavigatorKey.currentContext;
    if (navigatorContext == null || !_mode.canDrive) return;
    final next = await showModalBottomSheet<AppMode>(
      context: navigatorContext,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: context.khidma.background,
      builder: (context) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Your account',
              style: Theme.of(
                context,
              ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              'One account. Choose how you use KHIDMA.',
              style: TextStyle(color: context.khidma.mutedInk),
            ),
            const SizedBox(height: 22),
            ModeSwitcher(
              mode: _mode.mode,
              busy: _mode.switching,
              onChanged: (value) => Navigator.pop(context, value),
            ),
            if (onProfile != null) ...[
              const SizedBox(height: 12),
              ListTile(
                leading: const Icon(Icons.person_outline),
                title: const Text('View profile'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  Navigator.pop(context);
                  onProfile();
                },
              ),
            ],
          ],
        ),
      ),
    );
    if (next != null && next != _mode.mode) await _switch(next);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _mode,
    builder: (context, _) => AccountModeScope(
      service: _mode,
      open: _openAccount,
      child: AbsorbPointer(absorbing: _mode.switching, child: widget.child),
    ),
  );
}

class AccountModeScope extends InheritedWidget {
  const AccountModeScope({
    super.key,
    required this.service,
    required this.open,
    required super.child,
  });
  final AppModeService service;
  final Future<void> Function({VoidCallback? onProfile}) open;
  static AccountModeScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AccountModeScope>();
  @override
  bool updateShouldNotify(AccountModeScope oldWidget) => true;
}

/// Compact entry in the app bar, alongside the page's other account actions.
class AccountModeButton extends StatelessWidget {
  const AccountModeButton({super.key});
  @override
  Widget build(BuildContext context) {
    final account = AccountModeScope.maybeOf(context);
    if (account == null || !account.service.canDrive)
      return const SizedBox.shrink();
    return IconButton(
      tooltip: 'Account & mode',
      icon: const Icon(Icons.manage_accounts_outlined),
      onPressed: account.service.switching ? null : () => account.open(),
    );
  }
}

class AccountModeCard extends StatelessWidget {
  const AccountModeCard({super.key});
  @override
  Widget build(BuildContext context) {
    final account = AccountModeScope.maybeOf(context);
    if (account == null || !account.service.canDrive)
      return const SizedBox.shrink();
    return KhidmaMenuCard(
      child: ListTile(
        leading: Icon(
          account.service.isDriverMode
              ? Icons.work_outline
              : Icons.person_outline,
        ),
        title: Text(
          account.service.isDriverMode ? 'Job mode' : 'Normal mode',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: const Text('Switch mode on this account'),
        trailing: const Icon(Icons.swap_horiz_rounded),
        onTap: () => account.open(),
      ),
    );
  }
}

class ModeSwitcher extends StatelessWidget {
  const ModeSwitcher({
    super.key,
    required this.mode,
    required this.onChanged,
    this.busy = false,
  });
  final AppMode mode;
  final bool busy;
  final ValueChanged<AppMode> onChanged;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final value in AppMode.values) ...[
        if (value == AppMode.driver) const SizedBox(height: 12),
        Material(
          color: mode == value ? context.khidma.softGreen : context.khidma.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(
              color: mode == value
                  ? context.khidma.accent
                  : const Color(0xFFE8DCD3),
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 10,
            ),
            leading: Icon(
              value == AppMode.driver
                  ? Icons.work_outline_rounded
                  : Icons.person_outline_rounded,
              color: context.khidma.primary,
            ),
            title: Text(
              value == AppMode.driver ? 'Job' : 'Normal',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            subtitle: Text(
              value == AppMode.driver
                  ? 'Take rides, deliveries and manage your carpool.'
                  : 'Book services, explore campus and shop.',
            ),
            trailing: mode == value
                ? Icon(Icons.check_circle, color: context.khidma.accent)
                : Icon(Icons.circle_outlined, color: context.khidma.mutedInk),
            onTap: busy ? null : () => onChanged(value),
          ),
        ),
      ],
    ],
  );
}

class ModeRestrictedPage extends StatelessWidget {
  const ModeRestrictedPage({
    super.key,
    required this.requiredMode,
    this.message,
  });
  final AppMode requiredMode;
  final String? message;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Change your mode')),
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              requiredMode == AppMode.driver
                  ? Icons.work_outline
                  : Icons.person_outline,
              size: 48,
            ),
            const SizedBox(height: 16),
            Text(
              message ??
                  (requiredMode == AppMode.driver
                      ? AppModeService.driverMessage
                      : AppModeService.normalMessage),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            const Text(
              'Change mode in Profile, or hold the Profile tab.',
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    ),
  );
}
