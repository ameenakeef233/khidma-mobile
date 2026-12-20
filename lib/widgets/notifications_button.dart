import 'package:flutter/material.dart';

import '../pages/notifications_page.dart';
import '../services/app_mode_service.dart';
import 'khidma_design.dart';
import 'attention_badge.dart';
import '../services/notification_service.dart';

void openNotifications(BuildContext context, {bool? isDriver}) {
  final driver = isDriver ?? AppModeService.currentMode == AppMode.driver;
  Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => NotificationsPage(isDriver: driver),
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
  });
  final bool? isDriver;
  final bool filled;
  final int? unreadCount;
  @override
  State<NotificationsButton> createState() => _NotificationsButtonState();
}

class _NotificationsButtonState extends State<NotificationsButton> {
  late final _stream = widget.unreadCount == null ? _watchUnread() : null;

  Stream<int> _watchUnread() async* {
    yield* NotificationService().watchUnreadCount(includeMessages: false);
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
      onPressed: () => openNotifications(context, isDriver: widget.isDriver),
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
