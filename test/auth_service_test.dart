import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:fyptest/services/auth_service.dart';
import 'package:fyptest/services/booking_service.dart';

void main() {
  test(
    'invalid credentials surface auth failure without profile writes',
    () async {
      final requests = <http.Request>[];
      final client = SupabaseClient(
        'https://qa.invalid',
        'test-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient((request) async {
          requests.add(request);
          return http.Response(
            jsonEncode({
              'message': 'Invalid login credentials',
              'code': 'invalid_credentials',
            }),
            400,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      addTearDown(client.dispose);
      await expectLater(
        AuthService(client: client)
            .login(email: 'qa@example.invalid', password: 'synthetic'),
        throwsA(
          isA<AuthServiceException>().having(
            (e) => e.message,
            'message',
            'Invalid login credentials',
          ),
        ),
      );
      expect(requests, hasLength(1));
      expect(requests.single.url.path, '/auth/v1/token');
      expect(requests.single.url.queryParameters['grant_type'], 'password');
    },
  );

  test('unauthenticated role is student without querying profiles', () async {
    var calls = 0;
    final client = SupabaseClient(
      'https://qa.invalid',
      'test-key',
      httpClient: MockClient((_) async {
        calls++;
        return http.Response('[]', 200);
      }),
    );
    addTearDown(client.dispose);
    expect(await AuthService(client: client).getCurrentUserRole(), 1);
    expect(calls, 0);
  });

  test('unauthenticated driver cannot send accept request', () async {
    var calls = 0;
    final client = SupabaseClient(
      'https://qa.invalid',
      'test-key',
      httpClient: MockClient((_) async {
        calls++;
        return http.Response('[]', 200);
      }),
    );
    addTearDown(client.dispose);
    await expectLater(
      BookingService(client: client).acceptBooking('synthetic-booking'),
      throwsA(isA<BookingException>()),
    );
    expect(calls, 0);
  });

  test('repeated cancellation reports that no row transitioned', () async {
    late http.Request sent;
    final client = SupabaseClient(
      'https://qa.invalid',
      'test-key',
      httpClient: MockClient((request) async {
        sent = request;
        return http.Response(
          '[]',
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    addTearDown(client.dispose);
    await expectLater(
      BookingService(client: client).cancelBooking('synthetic-booking'),
      throwsA(
        isA<BookingException>().having(
          (e) => e.message,
          'message',
          contains('no longer'),
        ),
      ),
    );
    expect(sent.method, 'PATCH');
    expect(sent.url.queryParameters['id'], 'eq.synthetic-booking');
    expect(sent.url.queryParameters['status'], 'in.("finding_driver","accepted")');
    expect(jsonDecode(sent.body), {'status': 'cancelled'});
  });
}
