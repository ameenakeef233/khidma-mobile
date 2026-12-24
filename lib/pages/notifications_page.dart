import 'package:flutter/material.dart';

import '../models/notification.dart';
import '../services/notification_service.dart';
import '../widgets/app_banner_host.dart';
import '../widgets/khidma_design.dart';
import '../widgets/page_refresh.dart';
import '../widgets/service_state.dart';

class NotificationsPage extends StatefulWidget {
  const NotificationsPage({
    super.key,
    required this.isDriver,
    this.service,
    this.onOpen,
  });
  final bool isDriver;
  final NotificationService? service;
  final Future<void> Function(BuildContext, AppNotification)? onOpen;
  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  late final service = widget.service ?? NotificationService();
  final acknowledged = <String>{}, attempted = <String>{}, removed = <String>{};
  bool scheduled = false,
      reading = false,
      failed = false,
      initialReadAttempted = false;

  bool get visible =>
      (ModalRoute.of(context)?.isCurrent ?? true) &&
      TickerMode.valuesOf(context).enabled;
  void acknowledge(List<AppNotification> items) {
    if (scheduled || reading || !visible) return;
    final ids = items
        .where((n) => !n.isRead && !attempted.contains(n.id))
        .map((n) => n.id)
        .toList();
    if (ids.isEmpty && initialReadAttempted) return;
    scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      scheduled = false;
      if (!mounted || !visible || reading) return;
      final readAll = !initialReadAttempted;
      initialReadAttempted = true;
      attempted.addAll(ids);
      reading = true;
      try {
        if (readAll) {
          await service.markAllAsRead();
        } else {
          await service.markManyAsRead(ids);
        }
        if (mounted)
          setState(() {
            acknowledged.addAll(ids);
          });
      } catch (_) {
        if (mounted) setState(() => failed = true);
      } finally {
        reading = false;
        if (mounted) setState(() {});
      }
    });
  }

  Future<bool> remove(AppNotification item) async {
    try {
      await service.deleteNotification(item.id);
      return true;
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Unable to delete this notification. Try again.'),
          ),
        );
      return false;
    }
  }

  Future<void> open(AppNotification item) async {
    try {
      if (widget.onOpen != null) {
        await widget.onOpen!(context, item);
      } else {
        await openNotificationTarget(context, item, widget.isDriver);
      }
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Unable to open this update. Please try again.'),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.khidma.background,
    appBar: AppBar(centerTitle: true, title: const Text('Notifications')),
    body: PageRefresh(
      child: RecoverableStreamBuilder<List<AppNotification>>(
        createStream: service.watchNotifications,
        errorMessage: 'Your notifications could not be loaded. Check your connection and retry.',
        builder: (context, snapshot) {
          if (!snapshot.hasData)
            return const RefreshContent(
              child: Center(child: CircularProgressIndicator()),
            );
          final items =
              snapshot.data!.where((n) => !removed.contains(n.id)).toList()
                ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
          acknowledge(items);
          if (items.isEmpty)
            return const ServiceState(
              icon: Icons.notifications_none_rounded,
              title: 'You’re all caught up',
              message: 'Updates about rides, deliveries, purchases and your account will appear here.',
            );
          final groups = <String, List<AppNotification>>{};
          for (final item in items) {
            groups
                .putIfAbsent(notificationDay(item.createdAt), () => [])
                .add(item);
          }
          return ListView(
            padding: KhidmaLayout.pagePadding,
            children: [
              if (failed)
                Container(
                  margin: const EdgeInsets.only(top: 16),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: context.khidma.softGreen,
                    borderRadius: KhidmaLayout.smallRadius,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Some notifications could not be marked as read. Retry to clear their unread badges.',
                      ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(
                          onPressed: () => setState(() {
                            failed = false;
                            initialReadAttempted = false;
                            attempted.removeWhere(
                              (id) => !acknowledged.contains(id),
                            );
                          }),
                          child: const Text('Retry marking as read'),
                        ),
                      ),
                    ],
                  ),
                ),
              for (final group in groups.entries) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 24, bottom: 12),
                  child: Text(
                    group.key,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: context.khidma.mutedInk,
                    ),
                  ),
                ),
                Material(
                  color: context.khidma.card,
                  borderRadius: KhidmaLayout.cardRadius,
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      for (final (index, item) in group.value.indexed) ...[
                        if (index > 0)
                          const Divider(indent: 72, endIndent: 16, height: 1),
                        Dismissible(
                          key: ValueKey(item.id),
                          direction: DismissDirection.endToStart,
                          background: Container(
                            color: const Color(0xFFAA3939),
                            padding: const EdgeInsets.only(right: 20),
                            alignment: Alignment.centerRight,
                            child: const Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                Icon(Icons.delete_outline, color: Colors.white),
                                SizedBox(width: 8),
                                Text(
                                  'Delete',
                                  style: TextStyle(color: Colors.white),
                                ),
                              ],
                            ),
                          ),
                          confirmDismiss: (_) => remove(item),
                          onDismissed: (_) =>
                              setState(() => removed.add(item.id)),
                          child: _NotificationTile(
                            item: item,
                            unread:
                                !item.isRead && !acknowledged.contains(item.id),
                            onTap: () => open(item),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 16),
              Text(
                'Swipe left to delete a notification.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: context.khidma.mutedInk),
              ),
            ],
          );
        },
      ),
    ),
  );
}

String notificationDay(DateTime value, {DateTime? now}) {
  final date = value.toLocal(), today = (now ?? DateTime.now()).toLocal();
  if (DateUtils.isSameDay(date, today)) return 'Today';
  if (DateUtils.isSameDay(
    date,
    DateTime(today.year, today.month, today.day - 1),
  ))
    return 'Yesterday';
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${date.day} ${months[date.month - 1]}${date.year == today.year ? '' : ' ${date.year}'}';
}

String notificationTime(DateTime value, {DateTime? now}) {
  final age = (now ?? DateTime.now()).difference(value);
  if (age.inMinutes < 1) return 'Just now';
  if (age.inHours < 1) return '${age.inMinutes} min ago';
  if (age.inDays < 1) return '${age.inHours} hr ago';
  return '${age.inDays} ${age.inDays == 1 ? 'day' : 'days'} ago';
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile({
    required this.item,
    required this.unread,
    required this.onTap,
  });
  final AppNotification item;
  final bool unread;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final icon = switch (item.category) {
      NotificationCategory.jobs => Icons.work_outline,
      NotificationCategory.rides => Icons.directions_car_outlined,
      NotificationCategory.delivery => Icons.delivery_dining_outlined,
      NotificationCategory.marketplace => Icons.shopping_bag_outlined,
      NotificationCategory.community => Icons.people_outline,
      NotificationCategory.earnings => Icons.account_balance_wallet_outlined,
      NotificationCategory.account => Icons.person_outline,
      NotificationCategory.other => Icons.notifications_outlined,
    };
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: context.khidma.softGreen,
                borderRadius: BorderRadius.circular(13),
              ),
              child: Icon(icon, size: 21, color: context.khidma.accent),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        item.category.label,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: context.khidma.mutedInk,
                        ),
                      ),
                      Text(
                        notificationTime(item.createdAt),
                        style: TextStyle(
                          fontSize: 11,
                          color: context.khidma.mutedInk,
                        ),
                      ),
                      if (unread)
                        const Icon(
                          Icons.circle,
                          key: ValueKey('notification-unread'),
                          size: 7,
                          color: Colors.red,
                        ),
                    ],
                  ),
                  const SizedBox(height: 7),
                  Text(
                    item.englishTitle,
                    style: TextStyle(
                      fontSize: 15,
                      height: 1.35,
                      fontWeight: FontWeight.w700,
                      color: context.khidma.ink,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    item.englishBody,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.5,
                      color: context.khidma.mutedInk,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
