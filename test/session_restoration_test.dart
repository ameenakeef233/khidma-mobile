import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:fyptest/pages/session_bootstrap_page.dart';
import 'package:fyptest/services/auth_service.dart';

Map<String, dynamic> savedSession({required bool expired}) {
  final expires =
      DateTime.now()
          .add(Duration(hours: expired ? -2 : 2))
          .millisecondsSinceEpoch ~/
      1000;
  final payload = base64Url
      .encode(utf8.encode(jsonEncode({'exp': expires, 'sub': 'saved-user'})))
      .replaceAll('=', '');
  return {
    'access_token': 'e30.$payload.synthetic',
    'refresh_token': 'saved-refresh-token',
    'token_type': 'bearer',
    'expires_at': expires,
    'expires_in': expired ? -7200 : 7200,
    'user': {
      'id': 'saved-user',
      'email': 'student@example.invalid',
      'aud': 'authenticated',
      'app_metadata': <String, dynamic>{},
      'user_metadata': <String, dynamic>{},
      'created_at': '2026-01-01T00:00:00Z',
    },
  };
}

http.Response reply(Object data, [int status = 200]) => http.Response(
  jsonEncode(data),
  status,
  headers: {'content-type': 'application/json'},
);

Future<SupabaseClient> restoredClient(
  Future<http.Response> Function(http.Request) handler, {
  bool expired = true,
}) async {
  final client = SupabaseClient(
    'https://qa.invalid',
    'test-key',
    authOptions: const AuthClientOptions(autoRefreshToken: false),
    httpClient: MockClient(handler),
  );
  await client.auth.setInitialSession(
    jsonEncode(savedSession(expired: expired)),
  );
  return client;
}

Widget bootstrap(AuthService auth) => MaterialApp(
  home: SessionBootstrapPage(
    authService: auth,
    homeBuilder: (_) => const Scaffold(body: Text('Saved account home')),
    loginBuilder: (_) => const Scaffold(body: Text('Sign in required')),
  ),
);

void main() {
  test('reopening with an expired saved token refreshes silently and restores the same account', () async {
    final requests = <http.Request>[];
    final client = await restoredClient((request) async {
      requests.add(request);
      if (request.url.path.endsWith('/token')) {
        return reply(savedSession(expired: false));
      }
      return http.Response(
        jsonEncode({'id': 'saved-user'}),
        200,
        request: request,
        headers: {'content-type': 'application/json'},
      );
    });
    addTearDown(client.dispose);
    expect(client.auth.currentSession!.isExpired, true);
    expect(await AuthService(client: client).restoreSession(), true);
    expect(client.auth.currentUser!.id, 'saved-user');
    expect(requests.first.url.queryParameters['grant_type'], 'refresh_token');
    expect(requests.where((r) => r.url.path.endsWith('/logout')), isEmpty);
    expect(client.auth.currentSession!.isExpired, false);
  });

  testWidgets(
    'temporary connection failure preserves login and Retry succeeds',
    (tester) async {
      final auth = BootstrapAuth();
      await tester.pumpWidget(bootstrap(auth));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Your account is still saved'),
        findsOneWidget,
      );
      expect(find.text('Sign in required'), findsNothing);
      auth.connected = true;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('Saved account home'), findsOneWidget);
    },
  );

  testWidgets('revoked session opens login instead of retrying forever', (
    tester,
  ) async {
    final auth = BootstrapAuth()..saved = false;
    await tester.pumpWidget(bootstrap(auth));
    await tester.pumpAndSettle();
    expect(find.text('Sign in required'), findsOneWidget);
  });

  testWidgets(
    'connection recovery retries automatically without asking for a password',
    (tester) async {
      final auth = BootstrapAuth();
      await tester.pumpWidget(bootstrap(auth));
      await tester.pumpAndSettle();
      expect(find.text('Switch account'), findsOneWidget);
      expect(find.text('Back to sign in'), findsNothing);
      auth.connected = true;
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('Saved account home'), findsOneWidget);
      expect(auth.calls, 2);
    },
  );

  testWidgets(
    'returning to the app recovers automatically and does not retry in the background',
    (tester) async {
      final auth = BootstrapAuth();
      addTearDown(
        () => tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        ),
      );
      await tester.pumpWidget(bootstrap(auth));
      await tester.pumpAndSettle();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump(const Duration(seconds: 20));
      expect(auth.calls, 1);
      auth.connected = true;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('Saved account home'), findsOneWidget);
      expect(auth.calls, 2);
    },
  );

  testWidgets('SDK token recovery clears a stale Retry screen immediately', (
    tester,
  ) async {
    final auth = BootstrapAuth();
    await tester.pumpWidget(bootstrap(auth));
    await tester.pumpAndSettle();
    auth.connected = true;
    auth.events.add(
      AuthState(
        AuthChangeEvent.tokenRefreshed,
        Session.fromJson(savedSession(expired: false)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Saved account home'), findsOneWidget);
    expect(auth.calls, 2);
  });

  testWidgets(
    'an outage backs off instead of repeatedly refreshing in a loop',
    (tester) async {
      final auth = BootstrapAuth();
      await tester.pumpWidget(bootstrap(auth));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(auth.calls, 2);
      await tester.pump(const Duration(seconds: 2));
      expect(auth.calls, 2);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(auth.calls, 3);
      expect(auth.saved, true);
    },
  );

  test('invalid refresh token is removed by the SDK', () async {
    final client = await restoredClient(
      (_) async => reply({
        'message': 'Invalid Refresh Token: Refresh Token Not Found',
        'error_code': 'refresh_token_not_found',
      }, 400),
    );
    addTearDown(client.dispose);
    final subscription = client.auth.onAuthStateChange.listen(
      (_) {},
      onError: (Object _) {},
    );
    addTearDown(subscription.cancel);
    await expectLater(
      AuthService(client: client).restoreSession(),
      throwsA(isA<AuthException>()),
    );
    expect(client.auth.currentSession, isNull);
  });

  test(
    'valid saved session never needs the password or a token refresh',
    () async {
      final calls = <http.Request>[];
      final client = await restoredClient((r) async {
        calls.add(r);
        return http.Response(
          jsonEncode({'id': 'saved-user'}),
          200,
          request: r,
          headers: {'content-type': 'application/json'},
        );
      }, expired: false);
      addTearDown(client.dispose);
      expect(await AuthService(client: client).restoreSession(), true);
      expect(calls, hasLength(1));
      expect(calls.single.url.path, '/rest/v1/profiles');
    },
  );
}

class BootstrapAuth implements AuthService {
  BootstrapAuth() {
    addTearDown(events.close);
  }
  final events = StreamController<AuthState>.broadcast();
  int calls = 0;
  @override
  Stream<AuthState> get authEvents => events.stream;
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
  bool connected = false, saved = true;
  @override
  bool get hasSession => saved;
  @override
  Future<bool> restoreSession() async {
    calls++;
    if (!saved) throw const AuthException('Session revoked');
    if (!connected) throw const AuthServiceException('Offline');
    return true;
  }
}
