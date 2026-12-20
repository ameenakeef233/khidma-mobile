import 'package:supabase_flutter/supabase_flutter.dart';

import 'campus_service.dart';

class NavigationAttention {
  const NavigationAttention([this.counts = const {}]);
  final Map<String, dynamic> counts;
  int count(String key) => (counts[key] as num?)?.toInt() ?? 0;
  int at(int index, {required bool driver}) => count(
    (driver
        ? ['dashboard', 'jobs', 'earnings', 'community', 'profile']
        : ['home', 'transport', 'marketplace', 'community', 'profile'])[index],
  );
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
