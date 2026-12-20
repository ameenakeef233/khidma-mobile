import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:fyptest/services/auth_service.dart';
import 'package:fyptest/services/booking_service.dart';

import 'carpool_service_test.dart' show clientFor;

void main() {
  test(
    'unverified signup defers profile until authenticated sign-in',
    () async {
      final requests = <http.Request>[];
      final client = SupabaseClient(
        'https://qa.invalid',
        'test-key',
        authOptions: const AuthClientOptions(
          autoRefreshToken: false,
          authFlowType: AuthFlowType.implicit,
        ),
        httpClient: MockClient((request) async {
          requests.add(request);
          return http.Response(
            jsonEncode({
              'id': '00000000-0000-0000-0000-000000000123',
              'email': 'student@example.invalid',
              'aud': 'authenticated',
              'app_metadata': {},
              'user_metadata': {'name': 'Student'},
              'created_at': '2026-12-04T00:00:00Z',
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      addTearDown(client.dispose);
      final signedIn = await AuthService(client: client).register(
        name: 'Student',
        email: 'student@example.invalid',
        password: 'synthetic-password',
      );
      expect(signedIn, false);
      expect(requests, hasLength(1));
      expect(requests.single.url.path, '/auth/v1/signup');
      expect(jsonDecode(requests.single.body)['data']['name'], 'Student');
    },
  );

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

  test('unauthenticated lifecycle requests do not reach database', () async {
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
    final service = BookingService(client: client);
    for (final action in [
      service.cancelBooking,
      service.startTrip,
      service.completeTrip,
    ]) {
      await expectLater(
        action('synthetic-booking'),
        throwsA(isA<BookingException>()),
      );
    }
    expect(calls, 0);
  });

  test('successful account deletion clears the local auth session', () async {
    final client = await clientFor((request) async {
      if (request.url.path == '/rest/v1/campus_circles') {
        return http.Response('[]', 200, request: request, headers: {'content-type': 'application/json'});
      }
      expect(
        request.url.path,
        anyOf('/functions/v1/delete-account', '/auth/v1/logout'),
      );
      return http.Response(
        '{}',
        200,
        request: request,
        headers: {'content-type': 'application/json'},
      );
    });
    addTearDown(client.dispose);
    expect(client.auth.currentUser, isNotNull);
    await AuthService(client: client).deleteAccount();
    expect(client.auth.currentUser, isNull);
  });
}
