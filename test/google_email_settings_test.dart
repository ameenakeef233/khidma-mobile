import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
// ignore: depend_on_referenced_packages
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';
import 'package:fyptest/services/auth_service.dart';
import 'package:fyptest/services/google_auth_service.dart';
import 'package:fyptest/services/email_preferences_service.dart';
import 'package:fyptest/pages/account_settings_page.dart';
import 'package:fyptest/widgets/khidma_theme.dart';

import 'carpool_service_test.dart' show clientFor;

class Launcher extends UrlLauncherPlatform {
  final urls = <String>[];
  @override
  get linkDelegate => null;
  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    urls.add(url);
    return true;
  }
}

class MemoryAuthStorage extends GotrueAsyncStorage {
  final values = <String, String>{};
  @override
  Future<String?> getItem({required String key}) async => values[key];
  @override
  Future<void> setItem({required String key, required String value}) async {
    values[key] = value;
  }

  @override
  Future<void> removeItem({required String key}) async {
    values.remove(key);
  }
}

Future<SupabaseClient> googleClientFor(
  Future<http.Response> Function(http.Request) handler,
) async {
  final fixture = await clientFor(handler);
  final session = jsonEncode(fixture.auth.currentSession!.toJson());
  await fixture.dispose();
  final client = SupabaseClient(
    'https://qa.invalid',
    'test-key',
    authOptions: AuthClientOptions(
      autoRefreshToken: false,
      pkceAsyncStorage: MemoryAuthStorage(),
    ),
    httpClient: MockClient(handler),
  );
  await client.auth.recoverSession(session);
  return client;
}

const settings = <String, dynamic>{
  'enabled': true,
  'bookings': true,
  'payments': true,
  'reminders': true,
  'account': true,
  'delivery_ready': false,
  'email': 'verified@example.invalid',
};
void main() {
  late Launcher launcher;
  setUp(() {
    launcher = Launcher();
    UrlLauncherPlatform.instance = launcher;
  });
  test(
    'Google login uses the existing Supabase flow and registered app callback',
    () async {
      final client = await googleClientFor(
        (r) async => http.Response(
          '{"google_ready":true}',
          200,
          request: r,
          headers: {'content-type': 'application/json'},
        ),
      );
      addTearDown(client.dispose);
      await GoogleAuthService(client: client).start();
      final url = Uri.parse(launcher.urls.single);
      expect(url.path, '/auth/v1/authorize');
      expect(url.queryParameters['provider'], 'google');
      expect(url.queryParameters['redirect_to'], GoogleAuthService.callback);
      expect(url.queryParameters['prompt'], 'select_account');
      expect(url.queryParameters['scope'] ?? '', isNot(contains('gmail')));
    },
  );
  test('linking authorizes an identity for the current account without creating or merging profiles', () async {
    final calls = <http.Request>[];
    final client = await googleClientFor((r) async {
      calls.add(r);
      return http.Response(
        r.url.path.endsWith('khidma_auth_features')
            ? '{"google_ready":true}'
            : '{"url":"https://accounts.google.com/test"}',
        200,
        request: r,
        headers: {'content-type': 'application/json'},
      );
    });
    addTearDown(client.dispose);
    await GoogleAuthService(client: client).start(link: true);
    expect(client.auth.currentUser!.id, 'qa-rider');
    expect(calls.last.url.path, '/auth/v1/user/identities/authorize');
    expect(calls.last.headers['Authorization'], startsWith('Bearer '));
    expect(calls.any((r) => r.url.path.endsWith('/profiles')), isFalse);
  });
  test(
    'an unconfigured provider does not open a broken Google login page',
    () async {
      final client = await googleClientFor(
        (r) async => http.Response(
          '{"google_ready":false}',
          200,
          request: r,
          headers: {'content-type': 'application/json'},
        ),
      );
      addTearDown(client.dispose);
      await expectLater(
        GoogleAuthService(client: client).start(),
        throwsA(isA<AuthServiceException>()),
      );
      expect(launcher.urls, isEmpty);
    },
  );
  test(
    'linking a Google identity owned by another account gives a clear error',
    () async {
      final client = await googleClientFor(
        (r) async => http.Response(
          r.url.path.endsWith('khidma_auth_features')
              ? '{"google_ready":true}'
              : '{"error_code":"identity_already_exists","msg":"Identity is already linked"}',
          r.url.path.endsWith('khidma_auth_features') ? 200 : 422,
          request: r,
          headers: {'content-type': 'application/json'},
        ),
      );
      addTearDown(client.dispose);
      await expectLater(
        GoogleAuthService(client: client).start(link: true),
        throwsA(
          isA<AuthServiceException>().having(
            (e) => e.message,
            'message',
            contains('already linked'),
          ),
        ),
      );
      expect(launcher.urls, isEmpty);
      expect(client.auth.currentUser!.id, 'qa-rider');
    },
  );
  test('social sign-in preserves existing profiles and driver roles', () async {
    final calls = <http.Request>[];
    final client = await googleClientFor((r) async {
      calls.add(r);
      return http.Response(
        '{"id":"qa-rider"}',
        200,
        request: r,
        headers: {'content-type': 'application/json'},
      );
    });
    addTearDown(client.dispose);
    await AuthService(client: client).prepareSession();
    expect(calls, hasLength(1));
    expect(calls.single.method, 'GET');
  });
  testWidgets(
    'email settings save the master switch, keep category choices, and retain values on failure',
    (tester) async {
      var current = Map<String, dynamic>.from(settings);
      var fail = false;
      final writes = <Map<String, dynamic>>[];
      final client = (await tester.runAsync(
        () => clientFor((r) async {
          if (r.url.path.endsWith('khidma_save_email_settings')) {
            final values = Map<String, dynamic>.from(jsonDecode(r.body));
            writes.add(values);
            if (fail) {
              return http.Response(
                '{"message":"offline","code":"P0001"}',
                400,
                request: r,
                headers: {'content-type': 'application/json'},
              );
            }
            for (final e in values.entries) {
              current[e.key.substring(2)] = e.value;
            }
          }
          return http.Response(
            jsonEncode(current),
            200,
            request: r,
            headers: {'content-type': 'application/json'},
          );
        }),
      ))!;
      addTearDown(() => tester.runAsync(client.dispose));
      tester.view.physicalSize = const Size(320, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: KhidmaTheme.dark(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.8)),
            child: child!,
          ),
          home: AccountSettingsPage(
            googleService: GoogleAuthService(client: client),
            emailService: EmailPreferencesService(client: client),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final master = find.widgetWithText(SwitchListTile, 'Email notifications');
      await tester.scrollUntilVisible(
        master,
        220,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(master);
      await tester.pumpAndSettle();
      await tester.tap(master);
      await tester.pumpAndSettle();
      expect(writes.single['p_enabled'], false);
      expect(writes.single['p_payments'], true);
      fail = true;
      await tester.ensureVisible(master);
      await tester.pumpAndSettle();
      await tester.tap(master);
      await tester.pumpAndSettle();
      expect(tester.widget<SwitchListTile>(master).value, false);
      expect(writes, hasLength(2));
      await tester.scrollUntilVisible(
        find.text('Couldn’t save your email settings. Please try again.'),
        500,
        maxScrolls: 20,
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Couldn’t save your email settings. Please try again.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
