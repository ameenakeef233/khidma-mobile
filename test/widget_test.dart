import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:fyptest/pages/loginpage.dart';
import 'package:fyptest/pages/registerpage.dart';
import 'package:fyptest/services/quick_login_config.dart';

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
      authOptions: const FlutterAuthClientOptions(
        autoRefreshToken: false,
        detectSessionInUri: false,
        localStorage: EmptyLocalStorage(),
      ),
    );
  });
  tearDownAll(() => Supabase.instance.dispose());

  testWidgets('empty login is rejected without a network request', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: LoginPage()));
    await tester.tap(find.widgetWithText(ElevatedButton, 'Sign In'));
    await tester.pump();
    expect(find.text('Please enter your email and password.'), findsOneWidget);
  });

  testWidgets('registration validates required fields and short password', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: RegisterPage()));
    await tester.tap(find.widgetWithText(ElevatedButton, 'Create Account'));
    await tester.pump();
    expect(find.text('Please fill in all fields.'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(0), 'QA');
    await tester.enterText(find.byType(TextField).at(1), 'qa@example.invalid');
    await tester.enterText(find.byType(TextField).at(2), '123');
    await tester.enterText(find.byType(TextField).at(3), '123');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Create Account'));
    await tester.pump();
    expect(
      find.text('Password must be at least 6 characters.'),
      findsOneWidget,
    );
  });

  testWidgets('registration rejects mismatched password confirmation', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: RegisterPage()));
    await tester.enterText(find.byType(TextField).at(0), 'QA');
    await tester.enterText(find.byType(TextField).at(1), 'qa@example.invalid');
    await tester.enterText(find.byType(TextField).at(2), 'synthetic-pass');
    await tester.enterText(find.byType(TextField).at(3), 'different');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Create Account'));
    await tester.pump();
    expect(find.text('Passwords do not match.'), findsOneWidget);
    expect(find.text('Driver'), findsNothing);
  });

  testWidgets('normal mode defaults and demo switch is build-gated', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: LoginPage()));
    expect(find.text('Sign In'), findsOneWidget);
    expect(find.byType(TextField), findsNWidgets(2));
    await tester.enterText(find.byType(TextField).first, 'qa@example.invalid');
    if (QuickLoginConfig.enabled) {
      expect(QuickLoginConfig.accounts, hasLength(6));
      expect(
        QuickLoginConfig.accounts.map((account) => account.label),
        ['Amin', 'Akif', 'Arep', 'Nini', 'Ain', 'Arin'],
      );
      expect(find.text('Normal Login'), findsOneWidget);
      await tester.tap(find.text('Quick Login'));
      await tester.pump();
      expect(find.byType(TextField), findsNothing);
      expect(find.text('Sign In'), findsNothing);
      for (final label in ['Amin', 'Akif', 'Arep', 'Nini', 'Ain', 'Arin']) {
        expect(find.text(label), findsOneWidget);
      }
      for (final account in QuickLoginConfig.accounts) {
        final chip = tester.widget<ActionChip>(
          find.widgetWithText(ActionChip, account.label),
        );
        expect(chip.onPressed != null, account.configured);
      }
      await tester.tap(find.text('Normal Login'));
      await tester.pump();
      expect(find.text('Sign In'), findsOneWidget);
      expect(find.byType(TextField), findsNWidgets(2));
      expect(
        tester.widget<TextField>(find.byType(TextField).first).controller!.text,
        'qa@example.invalid',
      );
    } else {
      expect(QuickLoginConfig.accounts, isEmpty);
      expect(find.text('Quick Login'), findsNothing);
    }
  });

  for (final page in <String, Widget>{
    'Login': const LoginPage(),
    'Register': const RegisterPage(),
  }.entries) {
    testWidgets('${page.key} remains usable with keyboard and large text', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      tester.view.viewInsets = const FakeViewPadding(bottom: 340);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(1.3)),
            child: child!,
          ),
          home: page.value,
        ),
      );
      expect(tester.takeException(), isNull);
      final submit = find.widgetWithText(
        ElevatedButton,
        page.key == 'Login' ? 'Sign In' : 'Create Account',
      );
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.textContaining('Please'), findsOneWidget);
    });
  }
}
