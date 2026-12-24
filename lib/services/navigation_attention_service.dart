import 'package:supabase_flutter/supabase_flutter.dart';

import 'campus_service.dart';

class NavigationAttention {
  const NavigationAttention([this.counts = const {}]);
  final Map<String, dynamic> counts;
  int count(String key) => (counts[key] as num?)?.toInt() ?? 0;
  int at(int index, {required bool driver}) => count(
    (driver
        ? [
            'dashboard',
            'jobs',
            'earnings',
            'community',
            counts.containsKey('driver_profile') ? 'driver_profile' : 'profile',
          ]
        : ['home', 'transport', 'marketplace', 'community', 'profile'])[index],
  );

  List<AttentionReason> reasonsAt(int index, {required bool driver}) {
    if (count('version') < 2) return const [];
    final keys = driver
        ? [
            <String>[],
            <String>[],
            ['withdrawals'],
            ['conversations', 'handovers', 'invites'],
            ['notices'],
          ]
        : [
            ['delivery'],
            ['rides', 'carpool'],
            ['receipts'],
            ['conversations', 'handovers', 'invites'],
            ['rides', 'carpool', 'delivery', 'receipts', 'notices'],
          ];
    return [
      for (final key in keys[index])
        if (count(key) > 0) AttentionReason(key, count(key)),
    ];
  }
}

class AttentionReason {
  const AttentionReason(this.kind, this.count);
  final String kind;
  final int count;
  String get label => switch (kind) {
    'rides' => 'Private Ride payment${count == 1 ? '' : 's'} needed',
    'carpool' => 'Carpool payment${count == 1 ? '' : 's'} needed',
    'delivery' => 'Delivery payment${count == 1 ? '' : 's'} needed',
    'receipts' => 'Purchase update${count == 1 ? '' : 's'}',
    'notices' => 'Unread notification${count == 1 ? '' : 's'}',
    'withdrawals' => 'Withdrawal update${count == 1 ? '' : 's'}',
    'handovers' => 'Job handover${count == 1 ? '' : 's'} to review',
    'invites' => 'Group invitation${count == 1 ? '' : 's'}',
    _ => 'Unread message${count == 1 ? '' : 's'}',
  };
}

class NavigationAttentionService {
  NavigationAttentionService({SupabaseClient? client, CampusService? updates})
    : client = client ?? Supabase.instance.client,
      updates =
          updates ?? CampusService(client: client ?? Supabase.instance.client);
  final SupabaseClient client;
  final CampusService updates;
  Future<void> markSeen(String kind, Iterable<String> ids) async {
    if (client.auth.currentUser == null) return;
    final resources = ids.toSet().toList();
    if (resources.isEmpty) return;
    await client.rpc(
      'campus_mark_attention_seen',
      params: {'p_kind': kind, 'p_ids': resources},
    );
    updates.notifyChanges();
  }

  Stream<NavigationAttention> watch() => updates.watch(() async {
    if (client.auth.currentUser == null) return const NavigationAttention();
    return NavigationAttention(
      Map<String, dynamic>.from(
        await client.rpc('campus_navigation_attention'),
      ),
    );
  });
}
