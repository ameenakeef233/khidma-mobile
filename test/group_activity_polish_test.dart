import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fyptest/pages/create_group_page.dart';
import 'package:fyptest/widgets/activity_details.dart';
import 'package:fyptest/widgets/khidma_theme.dart';

import 'community_polish_test.dart' show CommunityFixture;

class GroupFixture extends CommunityFixture {
  final saved = <({String id, List<String> members, bool create})>[];
  bool fail = false;
  @override
  Future<List<Map<String, dynamic>>> mutualPeople([String search = '']) async =>
      [
        {'id': 'friend', 'name': 'Aina'},
        {'id': 'existing', 'name': 'Akif'},
      ];
  @override
  Future<void> saveGroup({
    required String id,
    required String name,
    required String description,
    required List<String> members,
    required bool create,
    String? imageUrl,
  }) async {
    saved.add((id: id, members: members, create: create));
    if (fail) throw StateError('offline');
  }
}

void main() {
  test('activity status separates service progress from payment', () {
    expect(activityStatusLabel('accepted'), 'Confirmed');
    expect(activityStatusLabel('finding_driver'), 'Finding a driver');
    expect(activityStatusLabel('pending', marketplace: true), 'Chat only');
    expect(
      activityStatusLabel(
        'pending',
        marketplace: true,
        dealMethod: 'delivery',
        paymentStatus: 'unpaid',
      ),
      'Awaiting payment',
    );
    expect(
      activityStatusLabel(
        'pending',
        marketplace: true,
        dealMethod: 'delivery',
        paymentStatus: 'paid',
      ),
      'Confirmed',
    );
    expect(activityStatusLabel('completed', marketplace: true), 'Completed');
    expect(
      activityStatusLabel('pending', marketplace: true, dealMethod: 'meetup'),
      'Arrange meetup',
    );
    expect(activityPaymentLabel('unpaid'), 'Not paid');
  });
  Future<void> mount(
    WidgetTester tester,
    GroupFixture service, {
    String? groupId,
  }) async {
    addTearDown(() => service.changes.close());
    await tester.pumpWidget(
      MaterialApp(
        theme: KhidmaTheme.light(),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => CreateGroupPage(
                    service: service,
                    groupId: groupId,
                    existingMembers: groupId == null ? {} : {'existing'},
                  ),
                ),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'group form selects friends and sends one atomic creation request',
    (tester) async {
      final service = GroupFixture();
      await mount(tester, service);
      expect(find.text('Add photo (optional)'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField).first, 'Study group');
      await tester.enterText(
        find.byType(TextFormField).last,
        'Library sessions',
      );
      tester.testTextInput.hide();
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Aina'),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Aina'));
      await tester.pump();
      tester.testTextInput.hide();
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('save-group')));
      await tester.pumpAndSettle();
      expect(service.saved.single.members, ['friend']);
      expect(service.saved.single.create, isTrue);
    },
  );
  testWidgets(
    'adding members excludes current members and keeps selection after failure',
    (tester) async {
      final service = GroupFixture()..fail = true;
      await mount(tester, service, groupId: 'group');
      expect(find.text('Akif'), findsNothing);
      await tester.ensureVisible(find.text('Aina'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Aina'));
      await tester.pump();
      await tester.ensureVisible(find.text('Add selected friends'));
      await tester.tap(find.text('Add selected friends'));
      await tester.pumpAndSettle();
      expect(service.saved.single.create, isFalse);
      expect(service.saved.single.id, 'group');
      expect(
        tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
        isTrue,
      );
    },
  );
  for (final service in [
    'Private ride',
    'Carpool',
    'Delivery',
    'Marketplace',
  ]) {
    testWidgets('$service summary fits a narrow screen and large text', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: KhidmaTheme.light(),
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 800),
              textScaler: TextScaler.linear(2),
            ),
            child: Scaffold(
              body: ListView(
                children: [
                  ActivitySummaryCard(
                    service: service,
                    id: '12345678',
                    status: 'completed',
                    date: DateTime(2026, 12, 20),
                    paymentStatus: 'paid',
                    dealMethod: 'delivery',
                    title: 'Campus library → Student residence',
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Completed'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
