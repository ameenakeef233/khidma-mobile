import 'dart:async';

import 'package:flutter/material.dart';

import 'khidma_design.dart';

enum AlertKind { success, error, info, warning }

/// Kunci global supaya overlay boleh dipanggil dari mana-mana (service, dll.)
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

abstract final class AppOverlay {
  static OverlayEntry? _loading;
  static OverlayEntry? _alert;
  static Completer<void>? _alertCompleter;
  static int _loadingDepth = 0;

  static OverlayState? get _overlay => appNavigatorKey.currentState?.overlay;

  // ---------- LOADING ----------
  static void showLoading([String message = 'Please wait...']) {
    if (_loading != null) {
      _loadingDepth++;
      return;
    }
    final o = _overlay;
    if (o == null) return;
    _loadingDepth = 1;
    _loading = OverlayEntry(
      builder: (_) =>
          _Backdrop(dismissible: false, child: _LoadingCard(message: message)),
    );
    o.insert(_loading!);
  }

  static void hideLoading() {
    if (_loadingDepth > 0) _loadingDepth--;
    if (_loadingDepth > 0) return;
    _loading?.remove();
    _loading = null;
  }

  /// Bungkus satu proses: loading keluar, siap -> hilang (walaupun error).
  static Future<T> run<T>(String message, Future<T> Function() task) async {
    showLoading(message);
    try {
      return await task();
    } finally {
      hideLoading();
    }
  }

  // ---------- ALERT ----------
  static void hideAlert() {
    final entry = _alert;
    _alert = null;
    entry?.remove();
    final completer = _alertCompleter;
    _alertCompleter = null;
    if (completer != null && !completer.isCompleted) completer.complete();
  }

  static Future<void> show({
    required AlertKind kind,
    required String title,
    String? message,
    String buttonLabel = 'OK',
  }) {
    final o = _overlay;
    if (o == null) return Future.value();
    hideAlert();
    final done = Completer<void>();
    _alertCompleter = done;
    late OverlayEntry entry;
    void close() {
      if (_alert == entry) {
        _alert = null;
        _alertCompleter = null;
        entry.remove();
      }
      if (!done.isCompleted) done.complete();
    }

    entry = OverlayEntry(
      builder: (_) => _Backdrop(
        dismissible: true,
        onTap: close,
        child: _AlertCard(
          kind: kind,
          title: title,
          message: message,
          buttonLabel: buttonLabel,
          onClose: close,
        ),
      ),
    );
    _alert = entry;
    o.insert(entry);
    return done.future;
  }

  static Future<void> success(String title, [String? message]) =>
      show(kind: AlertKind.success, title: title, message: message);

  static Future<void> error(String title, [String? message]) =>
      show(kind: AlertKind.error, title: title, message: message);

  static Future<void> info(String title, [String? message]) =>
      show(kind: AlertKind.info, title: title, message: message);

  static Future<void> warning(String title, [String? message]) =>
      show(kind: AlertKind.warning, title: title, message: message);
}

class _Backdrop extends StatefulWidget {
  const _Backdrop({required this.child, required this.dismissible, this.onTap});

  final Widget child;
  final bool dismissible;
  final VoidCallback? onTap;

  @override
  State<_Backdrop> createState() => _BackdropState();
}

class _BackdropState extends State<_Backdrop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  )..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final curved = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);
    return Material(
      type: MaterialType.transparency,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.dismissible ? widget.onTap : null,
        child: FadeTransition(
          opacity: curved,
          child: Container(
            color: Colors.black.withValues(alpha: 0.45),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 36),
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.9, end: 1).animate(curved),
              child: GestureDetector(
                onTap: () {}, // sentuh kad sendiri pun tutup ikut permintaan
                child: widget.child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LoadingCard extends StatelessWidget {
  const _LoadingCard({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(maxWidth: 300),
      padding: const EdgeInsets.fromLTRB(28, 28, 28, 24),
      decoration: BoxDecoration(
        color: context.khidma.card,
        borderRadius: BorderRadius.circular(28),
        boxShadow: const [
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 30,
            offset: Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(
            width: 44,
            height: 44,
            child: CircularProgressIndicator(strokeWidth: 4),
          ),
          const SizedBox(height: 18),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 15.5,
              color: context.khidma.ink,
              height: 1.3,
            ),
          ),
        ],
      ),
    );
  }
}

class _AlertCard extends StatelessWidget {
  const _AlertCard({
    required this.kind,
    required this.title,
    required this.message,
    required this.buttonLabel,
    required this.onClose,
  });

  final AlertKind kind;
  final String title;
  final String? message;
  final String buttonLabel;
  final VoidCallback onClose;

  (IconData, Color) get _style {
    switch (kind) {
      case AlertKind.success:
        return (Icons.check_rounded, const Color(0xFF2FB36D));
      case AlertKind.error:
        return (Icons.close_rounded, const Color(0xFFD64545));
      case AlertKind.warning:
        return (Icons.priority_high_rounded, const Color(0xFFE8A13A));
      case AlertKind.info:
        return (Icons.info_outline_rounded, const Color(0xFF2F6BFF));
    }
  }

  @override
  Widget build(BuildContext context) {
    final (icon, color) = _style;
    return Container(
      constraints: const BoxConstraints(maxWidth: 320),
      padding: const EdgeInsets.fromLTRB(24, 26, 24, 20),
      decoration: BoxDecoration(
        color: context.khidma.card,
        borderRadius: BorderRadius.circular(28),
        boxShadow: const [
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 30,
            offset: Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color, size: 34),
          ),
          const SizedBox(height: 16),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontWeight: FontWeight.w900,
              fontSize: 18,
              color: context.khidma.ink,
            ),
          ),
          if (message != null && message!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              message!,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                height: 1.4,
                color: context.khidma.mutedInk,
              ),
            ),
          ],
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: onClose,
              style: FilledButton.styleFrom(
                backgroundColor: color,
                minimumSize: const Size.fromHeight(46),
              ),
              child: Text(buttonLabel),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Tap outside or press OK to close',
            style: TextStyle(fontSize: 11, color: context.khidma.mutedInk),
          ),
        ],
      ),
    );
  }
}
