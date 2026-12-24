import 'package:supabase_flutter/supabase_flutter.dart';

import 'campus_service.dart';

List<Map<String, dynamic>> socialRows(dynamic value) => (value as List? ?? [])
    .map((row) => Map<String, dynamic>.from(row as Map))
    .toList();

/// Verified reputation belongs to an account, independently of its current mode.
class SocialService {
  SocialService({SupabaseClient? client, CampusService? updates})
    : client = client ?? Supabase.instance.client,
      updates =
          updates ?? CampusService(client: client ?? Supabase.instance.client);
  final SupabaseClient client;
  final CampusService updates;
  String get userId => client.auth.currentUser!.id;

  Future<Map<String, dynamic>> reviewDashboard() async =>
      Map<String, dynamic>.from(await client.rpc('social_dashboard'));

  Future<Map<String, dynamic>> dashboard() async {
    final data = await reviewDashboard();
    final activity = socialRows(data['activity']);
    if (activity.isEmpty) return data;
    final driverRanks = await ranks(
      activity
          .where((a) => a['kind'] == 'carpool')
          .map((a) => a['user_id'] as String),
      role: 'driver',
    );
    final sellerRanks = await ranks(
      activity
          .where((a) => a['kind'] == 'listing')
          .map((a) => a['user_id'] as String),
      role: 'seller',
    );
    return {
      ...data,
      'activity': [
        for (final a in activity)
          {
            ...a,
            'reputation': (a['kind'] == 'carpool'
                ? driverRanks
                : sellerRanks)[a['user_id']],
          },
      ],
    };
  }

  Future<int> attentionCount() async =>
      (await client.rpc('social_attention_count') as num).toInt();
  Future<Map<String, dynamic>?> profile(String id, {int offset = 0}) async {
    final result = await client.rpc(
      'social_profile',
      params: {'p_user': id, 'p_offset': offset},
    );
    return result == null ? null : Map<String, dynamic>.from(result);
  }

  Future<Map<String, dynamic>> people({
    String search = '',
    String scope = 'all',
    String? owner,
    int offset = 0,
  }) async => Map<String, dynamic>.from(
    await client.rpc(
      'social_people',
      params: {
        'p_search': search,
        'p_scope': scope,
        'p_owner': owner,
        'p_offset': offset,
      },
    ),
  );
  Future<Map<String, dynamic>?> reviewContext(
    String kind,
    String sourceId,
  ) async {
    final result = await client.rpc(
      'social_review_context',
      params: {'p_kind': kind, 'p_source': sourceId},
    );
    return result == null ? null : Map<String, dynamic>.from(result);
  }

  Future<void> review(
    String kind,
    String sourceId,
    int stars,
    String feedback,
  ) async {
    await client.rpc(
      'social_submit_review',
      params: {
        'p_kind': kind,
        'p_source': sourceId,
        'p_stars': stars,
        'p_feedback': feedback.trim(),
      },
    );
    updates.notifyChanges();
  }

  Future<void> follow(String id, bool following) async {
    await client.rpc(
      'social_follow',
      params: {'p_user': id, 'p_follow': following},
    );
    updates.notifyChanges();
  }

  Future<void> confirmReceipt(String order) async {
    await client.rpc('social_confirm_receipt', params: {'p_order': order});
    updates.notifyChanges();
  }

  Future<Map<String, dynamic>> ranks(
    Iterable<String> ids, {
    String? role,
  }) async {
    final users = ids.toSet().toList();
    final result = <String, dynamic>{};
    for (var i = 0; i < users.length; i += 200) {
      result.addAll(
        Map<String, dynamic>.from(
          await client.rpc(
            'social_rank',
            params: {
              'p_users': users.skip(i).take(200).toList(),
              'p_role': role,
            },
          ),
        ),
      );
    }
    return result;
  }
}

/// A confidence-adjusted score keeps a single 5-star review from overwhelming
/// an established reputation. Unreviewed accounts remain available to discover.
int compareReputation(Map? a, Map? b) {
  final score = ((b?['score'] as num?) ?? 0).compareTo(
    (a?['score'] as num?) ?? 0,
  );
  if (score != 0) return score;
  final reviews = ((b?['review_count'] as num?) ?? 0).compareTo(
    (a?['review_count'] as num?) ?? 0,
  );
  if (reviews != 0) return reviews;
  final affinity = (b?['is_following'] == true ? 1 : 0).compareTo(
    a?['is_following'] == true ? 1 : 0,
  );
  if (affinity != 0) return affinity;
  return ((b?['followers'] as num?) ?? 0).compareTo(
    (a?['followers'] as num?) ?? 0,
  );
}
