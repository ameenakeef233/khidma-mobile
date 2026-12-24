import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fyptest/navigation/main_navigation.dart';
import 'package:fyptest/services/navigation_attention_service.dart';
import 'package:fyptest/services/profile_service.dart';
import 'package:fyptest/widgets/navigation_attention_panel.dart';
import 'package:fyptest/pages/community_page.dart';
import 'package:fyptest/widgets/khidma_theme.dart';

import 'community_polish_test.dart' show CommunityFixture;

void main() {
  testWidgets(
    'Unread opens the marked chats and keeps read groups out of the way',
    (tester) async {
      final service = CommunityFixture()..withDirectChat = true;
      await tester.pumpWidget(
        MaterialApp(
          home: CommunityPage(service: service, initialUnreadOnly: true),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Aina'), findsOneWidget);
      expect(find.text('Campus friends'), findsNothing);
      await tester.tap(find.text('Unread'));
      await tester.pumpAndSettle();
      expect(find.text('Campus friends'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await service.changes.close();
    },
  );

  testWidgets('a failed refresh does not keep showing an old pending badge', (
    tester,
  ) async {
    final source = StreamController<NavigationAttention>.broadcast();
    addTearDown(source.close);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          bottomNavigationBar: MainNavigationBar(
            isDriver: false,
            selectedIndex: 0,
            onSelected: (_) {},
            attentionStream: source.stream,
            profileStream: Stream.value(null),
          ),
        ),
      ),
    );
    source.add(const NavigationAttention({'home': 2}));
    await tester.pumpAndSettle();
    NavigationDestination first() =>
        tester
                .widget<NavigationBar>(find.byType(NavigationBar))
                .destinations
                .first
            as NavigationDestination;
    expect((first().icon as Badge).isLabelVisible, true);
    source.addError(StateError('Connection unavailable'));
    await tester.pumpAndSettle();
    expect((first().icon as Badge).isLabelVisible, false);
    await tester.pumpWidget(const SizedBox());
  });

  for (final dark in [false, true]) {
    testWidgets(
      'attention bar fits narrow screens with large text: dark=$dark',
      (tester) async {
        tester.view.physicalSize = const Size(320, 700);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          MaterialApp(
            theme: dark ? KhidmaTheme.dark() : KhidmaTheme.light(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(1.7)),
              child: child!,
            ),
            home: Scaffold(
              bottomNavigationBar: NavigationAttentionPanel(
                attention: const NavigationAttention({
                  'version': 2,
                  'rides': 13,
                }),
                tab: 1,
                driver: false,
                onOpen: (_) {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('13 Private Ride payments needed'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets(
    'single pending reason names the service and opens that exact action',
    (tester) async {
      AttentionReason? selected;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            bottomNavigationBar: NavigationAttentionPanel(
              attention: const NavigationAttention({
                'version': 2,
                'delivery': 2,
              }),
              tab: 0,
              driver: false,
              onOpen: (reason) => selected = reason,
            ),
          ),
        ),
      );
      expect(find.text('2 Delivery payments needed'), findsOneWidget);
      await tester.tap(find.text('View'));
      expect(selected?.kind, 'delivery');
      expect(selected?.count, 2);
    },
  );

  testWidgets('several pending reasons show a clear selectable breakdown', (
    tester,
  ) async {
    AttentionReason? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          bottomNavigationBar: NavigationAttentionPanel(
            attention: const NavigationAttention({
              'version': 2,
              'rides': 2,
              'notices': 1,
            }),
            tab: 4,
            driver: false,
            onOpen: (reason) => selected = reason,
          ),
        ),
      ),
    );
    await tester.tap(find.text('View'));
    await tester.pumpAndSettle();
    expect(find.text('Private Ride payments needed'), findsOneWidget);
    expect(find.text('Unread notification'), findsOneWidget);
    await tester.tap(find.text('Unread notification'));
    await tester.pumpAndSettle();
    expect(selected?.kind, 'notices');
  });

  testWidgets('driver tabs do not flag the driver’s own customer payments', (
    tester,
  ) async {
    const attention = NavigationAttention({
      'version': 2,
      'rides': 9,
      'profile': 9,
      'driver_profile': 0,
    });
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          bottomNavigationBar: NavigationAttentionPanel(
            attention: attention,
            tab: 4,
            driver: true,
          ),
        ),
      ),
    );
    expect(find.text('View'), findsNothing);
    expect(attention.at(4, driver: true), 0);
  });

  testWidgets(
    'profile navigation follows photo changes and keeps the mode shortcut',
    (tester) async {
      final photos = StreamController<ProfileInfo?>.broadcast();
      addTearDown(photos.close);
      var held = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            bottomNavigationBar: MainNavigationBar(
              isDriver: false,
              selectedIndex: 4,
              onSelected: (_) {},
              onProfileLongPress: () => held = true,
              attention: const NavigationAttention(),
              profileStream: photos.stream,
            ),
          ),
        ),
      );
      photos.add(
        const ProfileInfo(
          name: 'Student',
          email: '',
          avatarUrl: 'https://example.invalid/photo-one.png',
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widgetList<Image>(find.byType(Image))
            .map((i) => (i.image as NetworkImage).url),
        everyElement('https://example.invalid/photo-one.png'),
      );
      expect(find.byType(Image), findsWidgets);
      photos.add(
        const ProfileInfo(
          name: 'Student',
          email: '',
          avatarUrl: 'https://example.invalid/photo-two.png',
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widgetList<Image>(find.byType(Image))
            .map((i) => (i.image as NetworkImage).url),
        everyElement('https://example.invalid/photo-two.png'),
      );
      await tester.longPress(find.byKey(const ValueKey('profile-navigation')));
      await tester.pumpAndSettle();
      expect(held, true);
      photos.add(null);
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
