import 'support/fake_google_maps.dart';

import 'package:fyptest/widgets/driver_job_hint.dart';

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:fyptest/navigation/main_navigation.dart';
import 'package:fyptest/pages/community_page.dart';
import 'package:fyptest/pages/homepage.dart';
import 'package:fyptest/pages/earnings_detail_page.dart';
import 'package:fyptest/pages/transport_hub_page.dart';
import 'package:fyptest/pages/explore_page.dart';
import 'package:fyptest/pages/marketplacepage.dart';
import 'package:fyptest/pages/notifications_page.dart';
import 'package:fyptest/pages/profilepage.dart';
import 'package:fyptest/services/app_mode_service.dart';
import 'package:fyptest/widgets/khidma_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(useFakeGoogleMaps);
  bool showAvailableJob = false;
  setUpAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/shared_preferences'),
          (call) async => call.method == 'getAll' ? <String, Object>{} : true,
        );
    await Supabase.initialize(
      url: 'https://qa.invalid',
      publishableKey: 'test-key',
      httpClient: MockClient((request) async {
        Object data = <Object>[];
        if (request.url.path == '/auth/v1/user' && request.method == 'PUT') {
          data = {
            'id': 'qa-driver',
            'aud': 'authenticated',
            'app_metadata': <String, Object>{},
            'user_metadata': jsonDecode(request.body)['data'],
            'created_at': '2026-01-01T00:00:00Z',
          };
        }
        if (showAvailableJob &&
            request.url.path == '/rest/v1/transport_bookings' &&
            request.url.queryParameters['status'] == 'eq.finding_driver') {
          data = [
            {
              'id': 'new-job',
              'rider_id': 'another-student',
              'status': 'finding_driver',
              'scheduled_at': '2026-12-21T14:30:00Z',
            },
          ];
        }
        if (request.url.path == '/rest/v1/profiles') {
          data = {
            'role': 2,
            'is_active': false,
            'avatar_url': null,
            'name': 'QA Driver',
            'email': 'qa@example.invalid',
          };
        }
        if (request.url.path == '/rest/v1/rpc/campus_radar_version') data = 3;
        if (request.url.path == '/rest/v1/rpc/campus_dashboard') {
          data = {
            'invites': [],
            'connections': [],
            'circles': [],
            'plans': [],
            'blocks': [],
          };
        }
        return http.Response(
          jsonEncode(data),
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

  Future<void> session(String mode) async {
    final payload = base64Url
        .encode(
          utf8.encode(jsonEncode({'exp': 4102444800, 'sub': 'qa-driver'})),
        )
        .replaceAll('=', '');
    await Supabase.instance.client.auth.recoverSession(
      jsonEncode({
        'access_token': 'e30.$payload.synthetic',
        'refresh_token': 'synthetic',
        'token_type': 'bearer',
        'expires_in': 3600,
        'user': {
          'id': 'qa-driver',
          'app_metadata': {},
          'user_metadata': {'khidma_mode': mode},
          'aud': 'authenticated',
          'created_at': '2026-01-01T00:00:00Z',
        },
      }),
    );
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await tester.pumpAndSettle();
  }

  Future<void> closeView(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    // Let the fake websocket unsubscribe timeout finish before cancelling reconnects.
    await tester.pump(const Duration(seconds: 12));
    await tester.runAsync(() async {
      await Supabase.instance.client.removeAllChannels();
      await Supabase.instance.client.realtime.disconnect();
    });
    await tester.pump();
  }

  for (final mode in ['normal', 'driver']) {
    testWidgets('Community social flows are available in $mode mode', (
      tester,
    ) async {
      await tester.runAsync(() => session(mode));
      await tester.pumpWidget(
        MaterialApp(theme: KhidmaTheme.light(), home: const CommunityPage()),
      );
      await settle(tester);
      expect(find.text('Chats'), findsOneWidget);
      expect(find.text('No chats yet'), findsOneWidget);
      expect(find.text('Change your mode'), findsNothing);
      expect(find.text('Find people'), findsNothing);
      await tester.enterText(find.byType(TextField), 'Aina');
      await tester.pump(const Duration(milliseconds: 350));
      await settle(tester);
      expect(find.text('Start a new chat'), findsOneWidget);
      expect(find.byType(CampusPeoplePage), findsNothing);
      await closeView(tester);
    });
  }
  testWidgets(
    'Job mode keeps jobs, earnings and community without Marketplace',
    (tester) async {
      await tester.runAsync(() => session('driver'));
      final mode = AppModeService(client: Supabase.instance.client);
      addTearDown(mode.dispose);
      await tester.runAsync(mode.load);
      await tester.pumpWidget(
        MaterialApp(
          theme: KhidmaTheme.light(),
          home: MainNavigation(modeService: mode),
        ),
      );
      await settle(tester);
      expect(
        find.widgetWithText(NavigationDestination, 'Dashboard'),
        findsOneWidget,
      );
      expect(
        tester.widget<HomePage>(find.byType(HomePage)).isDriverMode,
        isTrue,
      );
      expect(find.text('Fresh campus finds'), findsNothing);
      expect(find.text('Marketplace'), findsNothing);
      // A stale Home shortcut must not open Marketplace from Job mode.
      tester.widget<HomePage>(find.byType(HomePage)).onNavigateToTab!(2);
      await settle(tester);
      expect(find.byType(MarketplacePage), findsNothing);
      expect(find.text('Your next job\nstarts here.'), findsNothing);
      expect(find.text('Find available jobs'), findsOneWidget);
      tester.widget<HomePage>(find.byType(HomePage)).onOpenCommunity!();
      await settle(tester);
      expect(find.byType(CommunityPage), findsOneWidget);
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        3,
      );
      await tester.tap(find.byTooltip('Notifications'));
      await settle(tester);
      expect(find.byType(NotificationsPage), findsOneWidget);
      await tester.pageBack();
      await settle(tester);
      expect(find.byType(CommunityPage), findsOneWidget);
      await tester.tap(find.widgetWithText(NavigationDestination, 'Earnings'));
      await settle(tester);
      expect(find.byType(EarningsDetailPage), findsOneWidget);
      await tester.tap(find.text('Withdrawals'));
      await settle(tester);
      expect(find.byType(EarningsDetailPage), findsOneWidget);
      await tester.tap(find.widgetWithText(NavigationDestination, 'Profile'));
      await settle(tester);
      expect(find.byType(ProfilePage), findsOneWidget);
      await tester.tap(find.widgetWithText(NavigationDestination, 'Community'));
      await settle(tester);
      expect(find.byType(CommunityPage), findsOneWidget);
      await tester.tap(find.widgetWithText(NavigationDestination, 'Jobs'));
      await settle(tester);
      expect(find.text('Available'), findsOneWidget);
      expect(find.byTooltip('Job handovers'), findsNothing);
      expect(find.text('Available'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await closeView(tester);
    },
  );
  testWidgets('Normal Home job hint switches the account and opens Jobs', (
    tester,
  ) async {
    showAvailableJob = true;
    addTearDown(() => showAvailableJob = false);
    await tester.runAsync(() => session('normal'));
    final mode = AppModeService(client: Supabase.instance.client);
    addTearDown(mode.dispose);
    await tester.runAsync(mode.load);
    await tester.pumpWidget(
      MaterialApp(
        theme: KhidmaTheme.light(),
        home: MainNavigation(modeService: mode),
      ),
    );
    await settle(tester);
    expect(find.byType(DriverJobHint), findsOneWidget);
    expect(find.text('ACCEPT'), findsNothing);
    await tester.tap(find.byType(DriverJobHint));
    await settle(tester);
    expect(mode.isDriverMode, true);
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      DriverTab.jobs.index,
    );
    expect(find.text('Available'), findsOneWidget);
    expect(find.text('Shop in Market'), findsNothing);
    await closeView(tester);
  });

  testWidgets(
    'Normal Home opens Transport and Marketplace in their approved tabs',
    (tester) async {
      await tester.runAsync(() => session('normal'));
      final mode = AppModeService(client: Supabase.instance.client);
      addTearDown(mode.dispose);
      await tester.runAsync(mode.load);
      await tester.pumpWidget(
        MaterialApp(
          theme: KhidmaTheme.light(),
          home: MainNavigation(modeService: mode),
        ),
      );
      await settle(tester);
      expect(
        tester.widget<HomePage>(find.byType(HomePage)).isDriverMode,
        isFalse,
      );
      expect(find.text('Where are we heading?'), findsOneWidget);
      expect(find.byTooltip('Notifications'), findsNothing);
      await tester.tap(find.widgetWithText(NavigationDestination, 'Community'));
      await settle(tester);
      expect(find.byType(CommunityPage), findsOneWidget);
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        3,
      );
      await tester.tap(find.byTooltip('Notifications'));
      await settle(tester);
      expect(find.byType(NotificationsPage), findsOneWidget);
      await tester.pageBack();
      await settle(tester);
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        3,
      );

      await tester.tap(find.widgetWithText(NavigationDestination, 'Transport'));
      await settle(tester);
      expect(find.byType(TransportHubPage), findsOneWidget);
      expect(find.text('Every move,\nmade simple.'), findsNothing);
      expect(find.text('Transport'), findsWidgets);
      expect(find.text('Private Ride'), findsOneWidget);
      expect(find.text('Delivery'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Carpool'),
        250,
        scrollable: find
            .descendant(
              of: find.byType(TransportHubPage),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.text('Carpool'), findsOneWidget);
      await tester.tap(
        find.widgetWithText(NavigationDestination, 'Marketplace'),
      );
      await settle(tester);
      expect(find.byType(MarketplacePage), findsOneWidget);
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        2,
      );
      expect(tester.takeException(), isNull);
      await closeView(tester);
    },
  );
  testWidgets('Explore pushed from Home has a visible working return path', (
    tester,
  ) async {
    await tester.runAsync(() => session('normal'));
    var communityOpened = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: KhidmaTheme.light(),
        home: Builder(
          builder: (context) => Scaffold(
            body: SingleChildScrollView(
              child: HomeExploreSection(
                onOpenExplore: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(builder: (_) => const ExplorePage()),
                ),
                onOpenCommunity: () => communityOpened++,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Your campus community'));
    expect(communityOpened, 1);
    await tester.tap(find.text('See all'));
    await tester.pumpAndSettle();
    expect(find.byType(ExplorePage), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Explore campus'), findsOneWidget);
    await closeView(tester);
  });
  testWidgets(
    'Home discovery keeps Radar, Explore and Community usable with large text',
    (tester) async {
      await tester.runAsync(() => session('normal'));
      tester.view.physicalSize = const Size(320, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(2)),
            child: child!,
          ),
          home: Scaffold(
            body: SingleChildScrollView(
              child: HomeExploreSection(
                onOpenExplore: () {},
                onOpenCommunity: () {},
              ),
            ),
          ),
        ),
      );
      expect(find.text('Campus Live Radar'), findsOneWidget);
      expect(find.text('See all'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await closeView(tester);
    },
  );
}
