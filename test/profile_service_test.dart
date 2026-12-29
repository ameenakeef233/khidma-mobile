import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:fyptest/services/profile_service.dart';

import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Map<String, dynamic> authUser({
  String email = 'old@example.invalid',
  String? pending,
}) => {
  'id': 'qa-rider',
  'email': email,
  'new_email': pending,
  'app_metadata': {},
  'user_metadata': {},
  'aud': 'authenticated',
  'created_at': '2026-01-01T00:00:00Z',
};
http.Response reply(Object? body, {int status = 200}) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

Future<SupabaseClient> profileClientFor(
  Future<http.Response> Function(http.Request) handler,
) async {
  final client = SupabaseClient(
    'https://qa.invalid',
    'test-key',
    authOptions: const AuthClientOptions(
      autoRefreshToken: false,
      authFlowType: AuthFlowType.implicit,
    ),
    httpClient: MockClient((r) async {
      final response = await handler(r);
      return http.Response(
        response.body,
        response.statusCode,
        headers: response.headers,
        request: r,
      );
    }),
  );
  final payload = base64Url
      .encode(utf8.encode(jsonEncode({'exp': 4102444800, 'sub': 'qa-rider'})))
      .replaceAll('=', '');
  await client.auth.recoverSession(
    jsonEncode({
      'access_token': 'e30.$payload.synthetic',
      'refresh_token': 'synthetic',
      'token_type': 'bearer',
      'expires_in': 3600,
      'user': authUser(),
    }),
  );
  return client;
}

void main() {
  for (final input in [('', 'a@example.invalid'), ('Amir', 'bad-email')]) {
    test(
      'invalid profile details do not call Auth or write profile: $input',
      () async {
        final calls = <http.Request>[];
        final client = await profileClientFor((r) async {
          calls.add(r);
          return reply({});
        });
        addTearDown(client.dispose);
        await expectLater(
          ProfileService(client: client)
              .updateDetails(name: input.$1, email: input.$2),
          throwsA(isA<ProfileUpdateException>()),
        );
        expect(calls, isEmpty);
      },
    );
  }
  test(
    'name-only edit checks current Auth email and writes only own name',
    () async {
      final calls = <http.Request>[];
      final client = await profileClientFor((r) async {
        calls.add(r);
        return reply(r.method == 'GET' ? authUser() : {'id': 'qa-rider'});
      });
      addTearDown(client.dispose);
      final result = await ProfileService(client: client)
          .updateDetails(name: ' Amir New ', email: ' OLD@example.invalid ');
      expect(result.name, 'Amir New');
      expect(result.email, 'old@example.invalid');
      expect(result.pendingEmail, isNull);
      expect(calls.map((r) => r.method), ['GET', 'PATCH']);
      expect(jsonDecode(calls.last.body), {'name': 'Amir New'});
      expect(calls.last.url.queryParameters['id'], 'eq.qa-rider');
    },
  );
  for (final immediate in [false, true]) {
    test(
      'email edit uses Auth and reports ${immediate ? 'active' : 'pending'} email accurately',
      () async {
        final calls = <http.Request>[];
        final client = await profileClientFor((r) async {
          calls.add(r);
          if (r.method == 'GET') return reply(authUser());
          if (r.method == 'PUT')
            return reply(
              authUser(
                email: immediate
                    ? 'new@example.invalid'
                    : 'old@example.invalid',
                pending: immediate ? null : 'new@example.invalid',
              ),
            );
          return reply({'id': 'qa-rider'});
        });
        addTearDown(client.dispose);
        final result = await ProfileService(client: client)
            .updateDetails(name: 'Amir', email: 'NEW@example.invalid');
        expect(calls.map((r) => r.method), ['GET', 'PUT', 'PATCH']);
        expect(jsonDecode(calls[1].body)['email'], 'new@example.invalid');
        expect(calls[1].url.path, '/auth/v1/user');
        expect(jsonDecode(calls.last.body), {'name': 'Amir'});
        expect(
          result.email,
          immediate ? 'new@example.invalid' : 'old@example.invalid',
        );
        expect(result.pendingEmail, immediate ? null : 'new@example.invalid');
      },
    );
  }
  test(
    'retry of pending email saves name without sending another Auth request',
    () async {
      final calls = <http.Request>[];
      final client = await profileClientFor((r) async {
        calls.add(r);
        return reply(
          r.method == 'GET'
              ? authUser(pending: 'new@example.invalid')
              : {'id': 'qa-rider'},
        );
      });
      addTearDown(client.dispose);
      final result = await ProfileService(client: client)
          .updateDetails(name: 'Amir', email: 'new@example.invalid');
      expect(calls.map((r) => r.method), ['GET', 'PATCH']);
      expect(result.pendingEmail, 'new@example.invalid');
    },
  );
  test('Auth rejection preserves name and returns actionable error', () async {
    final calls = <http.Request>[];
    final client = await profileClientFor((r) async {
      calls.add(r);
      return r.method == 'GET'
          ? reply(authUser())
          : reply({
              'message': 'Email already registered',
              'code': 'email_exists',
            }, status: 422);
    });
    addTearDown(client.dispose);
    await expectLater(
      ProfileService(client: client)
          .updateDetails(name: 'New', email: 'taken@example.invalid'),
      throwsA(
        isA<ProfileUpdateException>().having(
          (e) => e.message,
          'message',
          'Email already registered',
        ),
      ),
    );
    expect(calls.map((r) => r.method), ['GET', 'PUT']);
  });
  for (final missing in [true, false]) {
    test(
      'name save ${missing ? 'missing row' : 'failure'} after Auth change reports partial result',
      () async {
        final client = await profileClientFor((r) async {
          if (r.method == 'GET') return reply(authUser());
          if (r.method == 'PUT')
            return reply(authUser(pending: 'new@example.invalid'));
          return missing
              ? reply(null)
              : reply({'message': 'offline', 'code': 'PGRST000'}, status: 503);
        });
        addTearDown(client.dispose);
        await expectLater(
          ProfileService(client: client)
              .updateDetails(name: 'New', email: 'new@example.invalid'),
          throwsA(
            isA<ProfileUpdateException>().having(
              (e) => e.message,
              'message',
              contains('email change was requested'),
            ),
          ),
        );
      },
    );
  }
  test('changed account cannot receive a profile write', () async {
    final calls = <http.Request>[];
    final client = await profileClientFor((r) async {
      calls.add(r);
      return reply({...authUser(), 'id': 'other'});
    });
    addTearDown(client.dispose);
    await expectLater(
      ProfileService(client: client)
          .updateDetails(name: 'New', email: 'old@example.invalid'),
      throwsA(
        isA<ProfileUpdateException>().having(
          (e) => e.message,
          'message',
          contains('account changed'),
        ),
      ),
    );
    expect(calls.map((r) => r.method), ['GET']);
  });
  test(
    'other profile reads use identity projection without email or GPS',
    () async {
      final calls = <http.Request>[];
      final client = await profileClientFor((r) async {
        calls.add(r);
        return reply({'name': 'Public identity', 'avatar_url': null});
      });
      addTearDown(client.dispose);
      final profile = await ProfileService(client: client).getProfile('other');
      expect(profile?.name, 'Public identity');
      expect(profile?.email, '');
      expect(calls.single.url.path, '/rest/v1/profile_directory');
      expect(
        calls.single.url.queryParameters['select'],
        isNot(contains('email')),
      );
      expect(
        calls.single.url.queryParameters['select'],
        isNot(contains('current_lat')),
      );
    },
  );
  test('own profile retains private account email', () async {
    final calls = <http.Request>[];
    final client = await profileClientFor((r) async {
      calls.add(r);
      return reply({'name': 'Owner', 'email': 'owner@example.invalid'});
    });
    addTearDown(client.dispose);
    final profile = await ProfileService(client: client).getProfile('qa-rider');
    expect(profile?.email, 'owner@example.invalid');
    expect(calls.single.url.path, '/rest/v1/profiles');
  });
}
