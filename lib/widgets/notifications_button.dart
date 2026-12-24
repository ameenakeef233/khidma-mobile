import 'package:flutter/material.dart';

import '../pages/notifications_page.dart';
import '../services/app_mode_service.dart';
import 'khidma_design.dart';
import 'attention_badge.dart';
import '../services/notification_service.dart';

void openNotifications(
  BuildContext context, {
  bool? isDriver,
  NotificationService? service,
}) {
  final driver = isDriver ?? AppModeService.currentMode == AppMode.driver;
  Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => NotificationsPage(isDriver: driver, service: service),
    ),
  );
}

/// Alerts stay separate from the conversations listed in Community.
class NotificationsButton extends StatefulWidget {
  const NotificationsButton({
    super.key,
    this.isDriver,
    this.filled = false,
    this.unreadCount,
    this.service,
  });
  final bool? isDriver;
  final bool filled;
  final int? unreadCount;
  final NotificationService? service;
  @override
  State<NotificationsButton> createState() => _NotificationsButtonState();
}

class _NotificationsButtonState extends State<NotificationsButton> {
  late final _stream = widget.unreadCount == null ? _watchUnread() : null;

  Stream<int> _watchUnread() async* {
    yield* (widget.service ?? NotificationService()).watchUnreadCount(
      includeMessages: false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final icon = StreamBuilder<int>(
      stream: _stream,
      builder: (context, snapshot) => AttentionBadge(
        count: widget.unreadCount ?? snapshot.data ?? 0,
        child: Icon(
          Icons.notifications_outlined,
          color: context.khidma.primary,
        ),
      ),
    );
    return IconButton(
      tooltip: 'Notifications',
      onPressed: () => openNotifications(
        context,
        isDriver: widget.isDriver,
        service: widget.service,
      ),
      style: widget.filled
          ? IconButton.styleFrom(
              backgroundColor: context.khidma.card,
              minimumSize: const Size(48, 48),
            )
          : null,
      icon: icon,
    );
  }
}
