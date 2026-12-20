import '../widgets/attention_viewed.dart';
import '../widgets/page_refresh.dart';
import '../widgets/service_state.dart';

import 'package:flutter/material.dart';

import '../models/notification.dart';
import '../services/notification_service.dart';
import '../widgets/khidma_design.dart';
import 'driver_jobs_page.dart';
import '../widgets/app_banner_host.dart';

class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key, required this.isDriver});

  final bool isDriver;

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  final _notificationService = NotificationService();

  Future<bool> _update(Future<void> Function() action) async {
    try {
      await action();
      return true;
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Unable to update notifications. Please try again.'),
          ),
        );
      return false;
    }
  }

  Future<void> _handleTap(AppNotification notification) async {
    await _update(() => _notificationService.markAsRead(notification.id));
    if (!mounted) return;
    await openNotificationTarget(context, notification, widget.isDriver);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          if (widget.isDriver)
            IconButton(
              icon: const Icon(Icons.work_outline),
              tooltip: 'Driver Hub',
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const DriverJobsPage()),
              ),
            ),
          IconButton(
            icon: const Icon(Icons.done_all),
            tooltip: 'Mark all read',
            onPressed: () => _update(_notificationService.markAllAsRead),
          ),
        ],
      ),
      body: PageRefresh(
        child: RecoverableStreamBuilder<List<AppNotification>>(
          createStream: () => _notificationService.watchNotifications(),
          builder: (context, snapshot) {
            if (!snapshot.hasData) {
              return RefreshContent(
                child: const Center(child: CircularProgressIndicator()),
              );
            }
            final notifications = snapshot.data!;
            if (notifications.isEmpty) {
              return RefreshContent(
                child: const Center(child: Text('No notifications yet.')),
              );
            }
            return ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: notifications.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final notification = notifications[index];
                return Dismissible(
                  key: ValueKey(notification.id),
                  direction: DismissDirection.endToStart,
                  background: Container(
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.only(right: 20),
                    decoration: BoxDecoration(
                      color: Colors.red,
                      borderRadius: KhidmaLayout.smallRadius,
                    ),
                    child: const Icon(Icons.delete, color: Colors.white),
                  ),
                  confirmDismiss: (_) => _update(
                    () => _notificationService.deleteNotification(
                      notification.id,
                    ),
                  ),
                  child: AttentionViewed(
                    kind: notification.isRead ? '' : 'notification',
                    id: notification.id,
                    child: InkWell(
                      onTap: () => _handleTap(notification),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: notification.isRead
                              ? context.khidma.card
                              : context.khidma.softGreen,
                          borderRadius: KhidmaLayout.smallRadius,
                          boxShadow: KhidmaLayout.cardShadow,
                        ),
                        child: Row(
                          children: [
                            if (!notification.isRead)
                              Container(
                                width: 8,
                                height: 8,
                                margin: const EdgeInsets.only(right: 10),
                                decoration: const BoxDecoration(
                                  color: Colors.red,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    notification.title,
                                    style: TextStyle(
                                      fontWeight: notification.isRead
                                          ? FontWeight.w600
                                          : FontWeight.w800,
                                    ),
                                  ),
                                  if (notification.body != null) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      notification.body!,
                                      style: TextStyle(
                                        color: context.khidma.mutedInk,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
