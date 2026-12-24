import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:fyptest/pages/loginpage.dart';
import 'package:fyptest/pages/registerpage.dart';
import 'package:fyptest/pages/quick_login_page.dart';
import 'package:fyptest/services/auth_service.dart';
import 'package:fyptest/services/google_auth_service.dart';
import 'package:fyptest/services/quick_login_config.dart';
import 'package:fyptest/widgets/khidma_theme.dart';

class AuthFixture implements AuthService {
  int logins = 0, registrations = 0, preparations = 0;
  bool signedInAfterRegistration = false;
  Completer<void>? pendingLogin;
  String? failure;
  @override
  Future<void> login({required String email, required String password}) async {
    logins++;
    if (failure != null) throw AuthServiceException(failure!);
    await pendingLogin?.future;
  }

  @override
  Future<bool> register({
    required String name,
    required String email,
    required String password,
  }) async {
    registrations++;
    return signedInAfterRegistration;
  }

  @override
  Future<void> prepareSession() async {
    preparations++;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class GoogleFixture extends GoogleAuthService {
  GoogleFixture() : super(client: Supabase.instance.client);
  int starts = 0;
  @override
  Future<void> start({bool link = false}) async {
    starts++;
    await client.auth.signInWithPassword(
      email: 'qa@example.invalid',
      password: 'synthetic',
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/shared_preferences'),
          (call) async => call.method == 'getAll' ? <String, Object>{} : true,
        );
    await Supabase.initialize(
      url: 'https://qa.invalid',
      publishableKey: 'synthetic-public-test-key',
      httpClient: MockClient((request) async {
        if (request.url.path.endsWith('/logout')) {
          return http.Response('', 204, request: request);
        }
        final claims = base64Url
            .encode(
              utf8.encode(
                jsonEncode({'exp': 4102444800, 'sub': 'auth-fixture'}),
              ),
            )
            .replaceAll('=', '');
        return http.Response(
          jsonEncode({
            'access_token': 'e30.$claims.synthetic',
            'refresh_token': 'synthetic',
            'token_type': 'bearer',
            'expires_in': 3600,
            'user': {
              'id': 'auth-fixture',
              'email': 'qa@example.invalid',
              'app_metadata': {},
              'user_metadata': {},
              'aud': 'authenticated',
              'created_at': '2026-01-01T00:00:00Z',
            },
          }),
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      }),
      authOptions: const FlutterAuthClientOptions(
        autoRefreshToken: false,
        detectSessionInUri: false,
        localStorage: EmptyLocalStorage(),
      ),
    );
  });
  tearDownAll(() => Supabase.instance.dispose());
  Future<void> mount(WidgetTester tester, Widget page) async {
    await tester.pumpWidget(
      MaterialApp(theme: KhidmaTheme.light(), home: page),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapSubmit(WidgetTester tester, String label) async {
    final button = find.widgetWithText(ElevatedButton, label);
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pump();
  }

  Future<void> fillRegistration(
    WidgetTester tester, {
    String password = 'synthetic-password',
    String? confirmation,
  }) async {
    for (final entry in [
      'Student',
      'student@example.invalid',
      password,
      confirmation ?? password,
    ].indexed) {
      final input = find.byType(TextField).at(entry.$1);
      await tester.ensureVisible(input);
      await tester.enterText(input, entry.$2);
    }
  }

  testWidgets(
    'login rejects empty and invalid fields without attempting authentication',
    (tester) async {
      final auth = AuthFixture();
      await mount(tester, LoginPage(authService: auth));
      await tapSubmit(tester, 'Sign in');
      expect(find.text('Enter your email address.'), findsOneWidget);
      expect(find.text('Enter your password.'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'invalid');
      await tester.enterText(find.byType(TextField).last, 'password');
      await tapSubmit(tester, 'Sign in');
      expect(find.text('Enter a valid email address.'), findsOneWidget);
      expect(auth.logins, 0);
    },
  );
  testWidgets(
    'registration validates required fields, short passwords and confirmation',
    (tester) async {
      final auth = AuthFixture();
      await mount(tester, RegisterPage(authService: auth));
      await tapSubmit(tester, 'Create account');
      expect(find.text('Enter your name.'), findsOneWidget);
      await fillRegistration(tester, password: '123');
      await tapSubmit(tester, 'Create account');
      expect(find.text('Use at least 6 characters.'), findsOneWidget);
      await fillRegistration(tester, confirmation: 'different');
      await tapSubmit(tester, 'Create account');
      expect(find.text('Passwords don’t match.'), findsOneWidget);
      expect(auth.registrations, 0);
    },
  );
  testWidgets(
    'email confirmation remains visible until the user returns to sign in',
    (tester) async {
      final auth = AuthFixture();
      await mount(tester, RegisterPage(authService: auth));
      await fillRegistration(tester);
      await tapSubmit(tester, 'Create account');
      await tester.pumpAndSettle();
      expect(auth.registrations, 1);
      expect(find.text('Check your email.'), findsOneWidget);
      expect(find.text('student@example.invalid'), findsOneWidget);
      expect(find.text('Back to sign in'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
    },
  );
  testWidgets(
    'password login disables duplicate submissions and does not trigger the Google callback',
    (tester) async {
      final auth = AuthFixture()..pendingLogin = Completer<void>();
      var entered = 0;
      await mount(
        tester,
        LoginPage(authService: auth, onAuthenticated: () => entered++),
      );
      await tester.enterText(
        find.byType(TextField).first,
        'student@example.invalid',
      );
      await tester.enterText(find.byType(TextField).last, 'password');
      await tapSubmit(tester, 'Sign in');
      expect(auth.logins, 1);
      expect(
        tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed,
        isNull,
      );
      await tester.runAsync(
        () => Supabase.instance.client.auth.signInWithPassword(
          email: 'qa@example.invalid',
          password: 'synthetic',
        ),
      );
      await tester.pump();
      expect(auth.preparations, 0);
      expect(entered, 0);
      auth.pendingLogin!.complete();
      await tester.pumpAndSettle();
      expect(entered, 1);
      expect(auth.logins, 1);
      await tester.runAsync(
        () => Supabase.instance.client.auth.signOut(scope: SignOutScope.local),
      );
    },
  );
  testWidgets('authentication errors keep the entered email and allow retry', (
    tester,
  ) async {
    final auth = AuthFixture()..failure = 'Invalid login credentials';
    await mount(tester, LoginPage(authService: auth));
    await tester.enterText(
      find.byType(TextField).first,
      'student@example.invalid',
    );
    await tester.enterText(find.byType(TextField).last, 'wrong');
    await tapSubmit(tester, 'Sign in');
    await tester.pumpAndSettle();
    expect(
      find.text('That email and password don’t match. Please try again.'),
      findsOneWidget,
    );
    expect(
      tester.widget<TextField>(find.byType(TextField).first).controller!.text,
      'student@example.invalid',
    );
    expect(
      tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed,
      isNotNull,
    );
  });
  testWidgets(
    'testing access is separate, build-gated and preserves normal login input',
    (tester) async {
      final auth = AuthFixture();
      await mount(tester, LoginPage(authService: auth));
      await tester.enterText(
        find.byType(TextField).first,
        'student@example.invalid',
      );
      expect(find.byType(SegmentedButton<bool>), findsNothing);
      expect(find.text('Amin'), findsNothing);
      if (QuickLoginConfig.enabled) {
        await tester.ensureVisible(find.text('Testing access'));
        await tester.tap(find.text('Testing access'));
        await tester.pumpAndSettle();
        expect(find.byType(QuickLoginPage), findsOneWidget);
        expect(find.byType(TextField), findsNothing);
        expect(QuickLoginConfig.accounts, hasLength(6));
        for (final account in QuickLoginConfig.accounts) {
          final tile = tester.widget<ListTile>(
            find.widgetWithText(ListTile, account.label),
          );
          expect(tile.enabled, account.configured);
        }
        await tester.tap(find.byTooltip('Back to sign in'));
        await tester.pumpAndSettle();
        expect(find.byType(TextField), findsNWidgets(2));
        expect(
          tester
              .widget<TextField>(find.byType(TextField).first)
              .controller!
              .text,
          'student@example.invalid',
        );
      } else {
        expect(find.text('Testing access'), findsNothing);
        expect(QuickLoginConfig.accounts, isEmpty);
      }
    },
  );
  for (final register in [false, true]) {
    testWidgets(
      'Google callback completes ${register ? 'registration' : 'login'} once without submitting email fields',
      (tester) async {
        final auth = AuthFixture();
        final google = GoogleFixture();
        var entered = 0;
        await mount(
          tester,
          register
              ? RegisterPage(
                  authService: auth,
                  googleService: google,
                  onAuthenticated: () => entered++,
                )
              : LoginPage(
                  authService: auth,
                  googleService: google,
                  onAuthenticated: () => entered++,
                ),
        );
        await tester.tap(
          find.widgetWithText(OutlinedButton, 'Continue with Google'),
        );
        for (var i = 0; i < 20 && entered == 0; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump();
        }
        await tester.pumpAndSettle();
        expect(entered, 1);
        expect(google.starts, 1);
        expect(auth.preparations, 1);
        expect(auth.logins, 0);
        expect(auth.registrations, 0);
        await tester.runAsync(
          () =>
              Supabase.instance.client.auth.signOut(scope: SignOutScope.local),
        );
      },
    );
  }
  if (QuickLoginConfig.enabled) {
    test('demo email cache follows the stable account ID and keeps other accounts separate', () async {
      final account = QuickLoginConfig.accounts.first;
      if (account.userId.isEmpty) return;
      SharedPreferences.setMockInitialValues({});
      await QuickLoginConfig.rememberEmail(
        account.userId,
        'linked@example.invalid',
      );
      expect(
        await QuickLoginConfig.emailFor(account),
        'linked@example.invalid',
      );
      const unrelated = QuickLoginAccount(
        'Other',
        'other@example.invalid',
        'synthetic',
        userId: 'unrelated-id',
      );
      expect(
        await QuickLoginConfig.emailFor(unrelated),
        'other@example.invalid',
      );
    });

    testWidgets(
      'Amin testing access uses normal authentication and prevents repeat taps',
      (tester) async {
        final auth = AuthFixture()..pendingLogin = Completer<void>();
        var entered = 0;
        await mount(
          tester,
          QuickLoginPage(authService: auth, onAuthenticated: () => entered++),
        );
        final amin = find.widgetWithText(ListTile, 'Amin');
        if (QuickLoginConfig.accounts.first.configured) {
          await tester.tap(amin);
          await tester.pump();
          expect(auth.logins, 1);
          expect(tester.widget<ListTile>(amin).enabled, false);
          auth.pendingLogin!.complete();
          await tester.pumpAndSettle();
          expect(entered, 1);
        } else {
          expect(tester.widget<ListTile>(amin).enabled, false);
        }
      },
    );
  }
  for (final dark in [false, true]) {
    for (final register in [false, true]) {
      testWidgets(
        '${register ? 'Register' : 'Login'} supports a narrow screen, keyboard and large text: dark=$dark',
        (tester) async {
          tester.view.physicalSize = const Size(320, 844);
          tester.view.devicePixelRatio = 1;
          tester.view.viewInsets = const FakeViewPadding(bottom: 320);
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          addTearDown(tester.view.resetViewInsets);
          await tester.pumpWidget(
            MaterialApp(
              theme: dark ? KhidmaTheme.dark() : KhidmaTheme.light(),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: const TextScaler.linear(1.7)),
                child: child!,
              ),
              home: register
                  ? RegisterPage(authService: AuthFixture())
                  : LoginPage(authService: AuthFixture()),
            ),
          );
          await tapSubmit(tester, register ? 'Create account' : 'Sign in');
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.text('Enter your email address.'), findsOneWidget);
          await tester.pumpWidget(const SizedBox());
        },
      );
    }
  }
}
