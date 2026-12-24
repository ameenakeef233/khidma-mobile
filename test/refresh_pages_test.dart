import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:fyptest/pages/marketplacepage.dart';
import 'package:fyptest/pages/community_page.dart';
import 'package:fyptest/pages/profilepage.dart';
import 'package:fyptest/pages/earnings_detail_page.dart';
import 'package:fyptest/models/marketplace_listing.dart';
import 'package:fyptest/models/earning_entry.dart';
import 'package:fyptest/services/profile_service.dart';
import 'package:fyptest/widgets/khidma_theme.dart';

import 'profile_marketplace_polish_test.dart'
    show
        initializePolishBackend,
        polishWidgets,
        MarketFixture,
        OwnSocialFixture;
import 'community_polish_test.dart' show CommunityFixture;
import 'earnings_dashboard_test.dart' show FixtureEarnings;

class RefreshMarket extends MarketFixture {
  int reads = 0;
  @override
  Stream<List<MarketplaceListing>> watchListings() {
    reads++;
    return super.watchListings();
  }
}

class RefreshCommunity extends CommunityFixture {
  int reads = 0;
  @override
  Future<Map<String, dynamic>> dashboard() {
    reads++;
    return super.dashboard();
  }
}

class RefreshProfile extends ProfileService {
  int reads = 0;
  @override
  Future<ProfileInfo?> getProfile(String id) async =>
      ProfileInfo(name: 'Amir ${++reads}', email: 'amir@example.invalid');
}

class RefreshEarnings extends FixtureEarnings {
  final sources = <String?>[];
  @override
  Stream<EarningsDashboard> watchDashboard({String? source}) {
    sources.add(source);
    return super.watchDashboard(source: source);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(initializePolishBackend);
  tearDownAll(() => Supabase.instance.dispose());
  Future<void> mount(WidgetTester tester, Widget page) async {
    await tester.pumpWidget(
      MaterialApp(theme: KhidmaTheme.light(), home: page),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await tester.pumpAndSettle();
  }

  Future<void> pull(WidgetTester tester, {Finder? scroll}) async {
    await tester.drag(
      scroll ?? find.byType(Scrollable).first,
      const Offset(0, 420),
    );
    await tester.pumpAndSettle();
  }

  polishWidgets('Marketplace pull re-reads while keeping the selected search', (
    tester,
  ) async {
    final service = RefreshMarket();
    addTearDown(service.events.close);
    await mount(tester, MarketplacePage(service: service));
    await tester.enterText(find.byType(TextField), 'lamp');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(service.reads, 1);
    await pull(tester);
    expect(service.reads, 2);
    expect(find.text('Study lamp'), findsOneWidget);
    expect(find.text('Campus textbook'), findsNothing);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'lamp',
    );
  });
  polishWidgets(
    'Community pull reloads its dashboard and preserves navigation',
    (tester) async {
      final service = RefreshCommunity()..hasRequest = false;
      final social = OwnSocialFixture();
      addTearDown(service.changes.close);
      addTearDown(social.updates.events.close);
      await mount(
        tester,
        CommunityPage(service: service, socialService: social),
      );
      await pull(tester);
      expect(service.reads, 2);
      expect(find.text('Campus friends'), findsOneWidget);
      expect(find.text('Find people'), findsNothing);
      expect(find.byTooltip('New group'), findsOneWidget);
    },
  );
  polishWidgets(
    'Profile pull reloads identity while retaining the follower card',
    (tester) async {
      final service = RefreshProfile();
      final social = OwnSocialFixture();
      addTearDown(social.updates.events.close);
      await mount(
        tester,
        ProfilePage(profileService: service, socialService: social),
      );
      expect(find.text('Amir 1'), findsOneWidget);
      await pull(tester);
      expect(service.reads, 2);
      expect(find.text('Amir 2'), findsOneWidget);
      expect(find.text('Followers'), findsOneWidget);
      expect(find.byTooltip('Edit profile'), findsOneWidget);
    },
  );
  polishWidgets(
    'Earnings pull works inside both tabs and retains the source filter',
    (tester) async {
      final service = RefreshEarnings();
      addTearDown(service.changes.close);
      await mount(tester, EarningsDetailPage(service: service));
      final chip = find.widgetWithText(ChoiceChip, 'Delivery');
      await tester.ensureVisible(chip);
      await tester.pumpAndSettle();
      await tester.tap(chip);
      await tester.pumpAndSettle();
      expect(service.sources.last, 'delivery');
      final scroll = find.byType(ListView).first;
      await tester.drag(scroll, const Offset(0, 1000));
      await tester.pumpAndSettle();
      final before = service.sources.length;
      await pull(tester, scroll: scroll);
      expect(service.sources.length, before + 1);
      expect(service.sources.last, 'delivery');
      await tester.tap(find.text('Withdrawals'));
      await tester.pumpAndSettle();
      final count = service.sources.length;
      await pull(tester, scroll: find.byType(ListView).last);
      expect(service.sources.length, count + 1);
      expect(service.sources.last, 'delivery');
    },
  );
}
