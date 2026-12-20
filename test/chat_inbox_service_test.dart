import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:fyptest/services/chat_inbox_service.dart';

import 'carpool_service_test.dart' show clientFor;

void main() {
  test(
    'Compatibility inbox uses one-person projection, never empty bookings',
    () async {
      final calls = <http.Request>[];
      final client = await clientFor((request) async {
        calls.add(request);
        return http.Response(
          jsonEncode([
            {
              'peer_id': 'akif',
              'title': 'Akif',
              'preview': 'Food has arrived',
              'time': '2026-12-19T12:00:00Z',
            },
            {'circle_id': 'group', 'title': 'Campus group'},
          ]),
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      });
      addTearDown(client.dispose);
      final rows = await ChatInboxService(client: client).getConversations();
      expect(rows, hasLength(1));
      expect(rows.single.sourceType, 'person');
      expect(rows.single.otherPartyId, 'akif');
      expect(rows.single.lastMessage, 'Food has arrived');
      expect(calls.single.url.path, '/rest/v1/rpc/campus_conversations');
    },
  );

  test('Signed-out chat loading performs no data reads', () async {
    final client = SupabaseClient(
      'https://qa.invalid',
      'test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    addTearDown(client.dispose);
    expect(await ChatInboxService(client: client).getConversations(), isEmpty);
  });
}
