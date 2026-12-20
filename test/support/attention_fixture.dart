import 'dart:async';

import 'package:fyptest/services/navigation_attention_service.dart';

class AttentionFixture implements NavigationAttentionService {
  AttentionFixture(this.counts);
  final Map<String, dynamic> counts;
  final changes = StreamController<NavigationAttention>.broadcast();
  final seen = <String>{};
  @override
  Stream<NavigationAttention> watch() async* {
    yield NavigationAttention({...counts});
    yield* changes.stream;
  }

  @override
  Future<void> markSeen(String kind, Iterable<String> ids) async {
    seen.addAll(ids.map((id) => '$kind:$id'));
    counts[switch (kind) {
          'withdrawal' => 'withdrawals',
          'invite' => 'invites',
          _ => kind,
        }] =
        0;
    changes.add(NavigationAttention({...counts}));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}
