import 'package:flutter/material.dart';

import '../models/notification.dart';
import '../services/notification_service.dart';
import '../widgets/khidma_design.dart';
import 'booking_detail_page.dart';
import 'carpool_ride_detail_page.dart';
import 'delivery_detail_page.dart';
import 'chat_inbox_page.dart';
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

  Future<void> _handleTap(AppNotification notification) async {
    await _notificationService.markAsRead(notification.id);
    if (!mounted) return;
    await openNotificationTarget(context, notification, widget.isDriver);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Inbox'),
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
            icon: const Icon(Icons.chat_bubble_outline),
            tooltip: 'Chats',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const ChatInboxPage()),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.done_all),
            tooltip: 'Mark all read',
            onPressed: () => _notificationService.markAllAsRead(),
          ),
        ],
      ),
      body: StreamBuilder<List<AppNotification>>(
        stream: _notificationService.watchNotifications(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final notifications = snapshot.data!;
          if (notifications.isEmpty) {
            return const Center(child: Text('Tiada notification lagi.'));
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
                onDismissed: (_) =>
                    _notificationService.deleteNotification(notification.id),
                child: InkWell(
                  onTap: () => _handleTap(notification),
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: notification.isRead
                          ? KhidmaColors.card
                          : KhidmaColors.softGreen,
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
                                    color: KhidmaColors.mutedInk,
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
              );
            },
          );
        },
      ),
    );
  }
}
