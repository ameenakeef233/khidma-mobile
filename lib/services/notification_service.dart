import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/notification.dart';
import 'campus_service.dart';

class NotificationService {
  NotificationService({SupabaseClient? client, CampusService? updates})
    : _client = client ?? Supabase.instance.client,
      _updates =
          updates ?? CampusService(client: client ?? Supabase.instance.client);

  final SupabaseClient _client;
  final CampusService _updates;

  Stream<List<AppNotification>> watchNotifications() =>
      _updates.watch(() async {
        final userId = _client.auth.currentUser?.id;
        if (userId == null) return <AppNotification>[];
        final rows = await _client
            .from('notifications')
            .select()
            .eq('user_id', userId)
            .order('created_at', ascending: false);
        return rows.map(AppNotification.fromMap).toList();
      });

  Stream<int> watchUnreadCount({bool includeMessages = true}) =>
      _updates.watch(() async {
        final uid = _client.auth.currentUser?.id;
        if (uid == null) return 0;
        final notifications = await _client
            .from('notifications')
            .select('id')
            .eq('user_id', uid)
            .eq('is_read', false);
        var count = notifications.length;
        if (CampusService.enabled && includeMessages) {
          final conversations = await CampusService(client: _client).inbox();
          count += conversations.fold<int>(
            0,
            (total, row) => total + ((row['unread'] as num?)?.toInt() ?? 0),
          );
        }
        return count;
      });

  Future<void> markManyAsRead(Iterable<String> ids) async {
    final userId = _client.auth.currentUser?.id;
    final values = ids.where((id) => id.isNotEmpty).toSet().toList();
    if (userId == null || values.isEmpty) return;
    for (var start = 0; start < values.length; start += 100) {
      final end = start + 100 < values.length ? start + 100 : values.length;
      await _client
          .from('notifications')
          .update({'is_read': true})
          .eq('user_id', userId)
          .eq('is_read', false)
          .inFilter('id', values.sublist(start, end));
    }
    _updates.notifyChanges();
  }

  Future<void> deleteNotification(String id) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return;
    await _client
        .from('notifications')
        .delete()
        .eq('id', id)
        .eq('user_id', userId);
    _updates.notifyChanges();
  }

  Future<void> markAsRead(String id) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return;
    await _client
        .from('notifications')
        .update({'is_read': true})
        .eq('id', id)
        .eq('user_id', userId);
    _updates.notifyChanges();
  }

  Future<void> markAllAsRead() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return;
    await _client
        .from('notifications')
        .update({'is_read': true})
        .eq('user_id', userId)
        .eq('is_read', false);
    _updates.notifyChanges();
  }
}
