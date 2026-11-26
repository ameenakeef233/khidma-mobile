import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:fyptest/services/chat_service.dart';
import 'carpool_service_test.dart' show clientFor;

void main() {
  test('text is trimmed and scoped to booking and authenticated sender', () async {
    final calls = <http.Request>[];
    final client = await clientFor((request) async {
      calls.add(request);
      return http.Response('', 201, request: request);
    });
    addTearDown(client.dispose);
    await ChatService(client: client).sendText('qa-booking', '  Hello  ');
    expect(calls, hasLength(1));
    expect(calls.single.method, 'POST');
    expect(calls.single.url.path, '/rest/v1/booking_messages');
    expect(jsonDecode(calls.single.body), {
      'booking_id': 'qa-booking', 'sender_id': 'qa-rider', 'message': 'Hello',
    });
  });

  test('blank text makes no database request', () async {
    final client = await clientFor((request) async {
      fail('Unexpected request: ${request.url}');
    });
    addTearDown(client.dispose);
    await ChatService(client: client).sendText('qa-booking', '   ');
  });

  test('failed send surfaces a chat exception', () async {
    final client = await clientFor((request) async => http.Response(
      '{"message":"Denied","code":"42501"}', 403, request: request,
      headers: {'content-type': 'application/json'},
    ));
    addTearDown(client.dispose);
    await expectLater(ChatService(client: client).sendText('qa-booking', 'Hello'),
      throwsA(isA<ChatException>().having((e) => e.message, 'message', 'Denied')));
  });

  test('missing session rejects send', () async {
    final client = SupabaseClient('https://qa.invalid', 'test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false));
    addTearDown(client.dispose);
    await expectLater(ChatService(client: client).sendText('qa-booking', 'Hello'),
      throwsA(isA<ChatException>()));
  });
}
