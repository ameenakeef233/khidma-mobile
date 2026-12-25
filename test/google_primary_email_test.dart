import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:fyptest/services/auth_service.dart';
import 'package:fyptest/services/google_auth_service.dart';
import 'package:fyptest/services/email_preferences_service.dart';
import 'package:fyptest/services/profile_service.dart';
import 'package:fyptest/pages/account_settings_page.dart';

import 'carpool_service_test.dart' show clientFor;

Map<String, dynamic> linkedUser(SupabaseClient client, String email) => {
  ...client.auth.currentUser!.toJson(),
  'email': email,
  'email_confirmed_at': '2026-01-01T00:00:00Z',
  'identities': [
    {
      'id': 'google-subject',
      'identity_id': 'identity',
      'user_id': 'qa-rider',
      'provider': 'google',
      'identity_data': {
        'email': 'google@example.invalid',
        'email_verified': true,
      },
    },
  ],
};

Future<void> recoverLinked(SupabaseClient client) async {
  await client.auth.recoverSession(
    jsonEncode({
      ...client.auth.currentSession!.toJson(),
      'user': linkedUser(client, 'legacy@example.invalid'),
    }),
  );
  expect(
    AuthService.googleEmail(client.auth.currentUser),
    'google@example.invalid',
  );
}

http.Response reply(Object? value, [int status = 200]) => http.Response(
  jsonEncode(value),
  status,
  headers: {'content-type': 'application/json'},
);

void main() {
  for (final status in [409, 503]) {
    test(
      'email sync $status does not block an authenticated account from entering the app',
      () async {
        late SupabaseClient client;
        final calls = <http.Request>[];
        client = await clientFor((request) async {
          calls.add(request);
          if (request.url.path.endsWith('/sync-google-email')) {
            return reply({
              'error': 'That Google email belongs to another KHIDMA account.',
            }, status);
          }
          if (request.url.path.endsWith('/token')) {
            return reply({
              ...client.auth.currentSession!.toJson(),
              'user': linkedUser(client, 'legacy@example.invalid'),
            });
          }
          if (request.url.path.endsWith('/profiles')) {
            return http.Response(
              '{"id":"qa-rider"}',
              200,
              request: request,
              headers: {'content-type': 'application/json'},
            );
          }
          if (request.url.path.endsWith('/logout')) return reply({});
          throw StateError(
            'Unexpected auth request ${request.method} ${request.url.path}',
          );
        });
        addTearDown(client.dispose);
        await recoverLinked(client);
        try {
          await AuthService(client: client)
              .login(email: 'legacy@example.invalid', password: 'synthetic');
        } on AuthServiceException catch (error) {
          fail(error.message);
        }
        expect(client.auth.currentUser!.id, 'qa-rider');
        expect(client.auth.currentUser!.email, 'legacy@example.invalid');
        expect(calls.where((r) => r.url.path.endsWith('/logout')), isEmpty);
        expect(calls.last.url.path, endsWith('/profiles'));
        await expectLater(
          AuthService(client: client).synchronizeGoogleEmail(),
          throwsA(isA<GoogleEmailSyncException>()),
        );
      },
    );
  }

  test(
    'an account change during refresh remains a fatal identity mismatch',
    () async {
      late SupabaseClient client;
      var profiles = 0;
      client = await clientFor((request) async {
        if (request.url.path.endsWith('/sync-google-email')) {
          return reply({
            'linked': true,
            'changed': true,
            'email': 'google@example.invalid',
          });
        }
        if (request.url.path.endsWith('/token')) {
          return reply({
            ...client.auth.currentSession!.toJson(),
            'user': {
              ...linkedUser(client, 'google@example.invalid'),
              'id': 'different-user',
            },
          });
        }
        profiles++;
        return reply({});
      });
      addTearDown(client.dispose);
      await recoverLinked(client);
      await expectLater(
        AuthService(client: client).prepareSession(),
        throwsA(
          isA<AuthServiceException>().having(
            (e) => e.message,
            'message',
            contains('account changed'),
          ),
        ),
      );
      expect(profiles, 0);
    },
  );

  test(
    'legacy accounts without a Google identity do not change email',
    () async {
      var requests = 0;
      final client = await clientFor((r) async {
        requests++;
        return reply({});
      });
      addTearDown(client.dispose);
      await AuthService(client: client).synchronizeGoogleEmail();
      expect(requests, 0);
    },
  );

  test('session preparation synchronizes Google email, refreshes the same user and preserves the existing profile', () async {
    late SupabaseClient client;
    final calls = <http.Request>[];
    client = await clientFor((r) async {
      calls.add(r);
      if (r.url.path.endsWith('/sync-google-email')) {
        return reply({
          'linked': true,
          'changed': true,
          'email': 'google@example.invalid',
        });
      }
      if (r.url.path.endsWith('/token')) {
        return reply({
          ...client.auth.currentSession!.toJson(),
          'user': linkedUser(client, 'google@example.invalid'),
        });
      }
      return http.Response(
        '{"id":"qa-rider"}',
        200,
        request: r,
        headers: {'content-type': 'application/json'},
      );
    });
    addTearDown(client.dispose);
    await recoverLinked(client);
    await AuthService(client: client).prepareSession();
    expect(client.auth.currentUser!.id, 'qa-rider');
    expect(client.auth.currentUser!.email, 'google@example.invalid');
    expect(jsonDecode(calls.first.body), isEmpty);
    expect(calls[1].url.queryParameters['grant_type'], 'refresh_token');
    expect(calls.last.url.path, '/rest/v1/profiles');
    expect(calls.last.method, 'GET');
    expect(calls.where((r) => r.method == 'PATCH'), isEmpty);
  });

  test(
    'failed email synchronization retains the account and can be retried',
    () async {
      final client = await clientFor(
        (r) async => reply({'error': 'unavailable'}, 503),
      );
      addTearDown(client.dispose);
      await recoverLinked(client);
      await expectLater(
        AuthService(client: client).synchronizeGoogleEmail(),
        throwsA(isA<AuthServiceException>()),
      );
      expect(client.auth.currentUser!.email, 'legacy@example.invalid');
      expect(client.auth.currentUser!.id, 'qa-rider');
    },
  );

  test(
    'Google-linked users cannot request a second email through profile editing',
    () async {
      late SupabaseClient client;
      final calls = <http.Request>[];
      client = await clientFor((r) async {
        calls.add(r);
        return reply(linkedUser(client, 'google@example.invalid'));
      });
      addTearDown(client.dispose);
      await recoverLinked(client);
      await expectLater(
        ProfileService(client: client)
            .updateDetails(name: 'Student', email: 'different@example.invalid'),
        throwsA(isA<ProfileUpdateException>()),
      );
      expect(calls.map((r) => r.method), ['GET']);
    },
  );

  testWidgets(
    'account settings synchronizes once after linking and reloads the notification recipient',
    (tester) async {
      late SupabaseClient client;
      var syncs = 0;
      client = (await tester.runAsync(() async {
        final result = await clientFor((r) async {
          http.Response reply(Object? value) => http.Response(
            jsonEncode(value),
            200,
            request: r,
            headers: {'content-type': 'application/json'},
          );
          if (r.url.path.endsWith('/sync-google-email')) {
            syncs++;
            return reply({
              'linked': true,
              'changed': true,
              'email': 'google@example.invalid',
            });
          }
          if (r.url.path.endsWith('/token')) {
            return reply({
              ...client.auth.currentSession!.toJson(),
              'user': linkedUser(client, 'google@example.invalid'),
            });
          }
          return reply({
            'email': syncs > 0
                ? 'google@example.invalid'
                : 'legacy@example.invalid',
            'enabled': true,
            'bookings': true,
            'payments': true,
            'reminders': true,
            'account': true,
            'delivery_ready': false,
          });
        });
        await recoverLinked(result);
        return result;
      }))!;
      addTearDown(() => tester.runAsync(client.dispose));
      await tester.pumpWidget(
        MaterialApp(
          home: AccountSettingsPage(
            googleService: GoogleAuthService(client: client),
            emailService: EmailPreferencesService(client: client),
          ),
        ),
      );
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pumpAndSettle();
        if (find
                .text('Send important updates to google@example.invalid')
                .evaluate()
                .isNotEmpty &&
            client.auth.currentUser!.email == 'google@example.invalid') {
          break;
        }
      }
      expect(
        syncs,
        1,
        reason: tester.allWidgets
            .whereType<Text>()
            .map((w) => w.data)
            .join(' | '),
      );
      expect(
        find.text('Send important updates to google@example.invalid'),
        findsOneWidget,
      );
      expect(find.textContaining('legacy@example.invalid'), findsNothing);
      expect(client.auth.currentUser!.email, 'google@example.invalid');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
