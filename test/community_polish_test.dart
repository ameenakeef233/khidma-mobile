import 'support/attention_fixture.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fyptest/pages/community_page.dart';
import 'package:fyptest/services/campus_service.dart';
import 'package:fyptest/models/unified_conversation.dart';
import 'package:fyptest/widgets/attention_badge.dart';
import 'package:fyptest/widgets/khidma_theme.dart';

class CommunityFixture implements CampusService {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
  final changes = StreamController<void>.broadcast();
  final actions = <String>[];
  bool hasRequest = true;
  bool hasInvite = false;
  bool empty = false;
  @override
  String get userId => 'me';
  @override
  Future<List<Map<String, dynamic>>> people(String search) async => [
    {'id': 'friend', 'name': 'Aina'},
    {'id': 'new-friend', 'name': 'Aina New'},
  ];
  @override
  Future<List<Map<String, dynamic>>> mutualPeople([String search = '']) async =>
      [];
  @override
  Future<List<UnifiedConversation>> serviceChats() async => [];
  @override
  void notifyChanges() => changes.add(null);
  bool withDirectChat = false;
  @override
  Future<List<Map<String, dynamic>>> inbox() async => [
    if (withDirectChat)
      {
        'peer_id': 'friend',
        'title': 'Aina',
        'preview': 'See you at the library',
        'time': '2026-12-17T04:00:00Z',
        'unread': 2,
      },
  ];
  @override
  Future<List<Map<String, dynamic>>> messages({
    String? circleId,
    String? peerId,
    Map<String, dynamic>? before,
  }) async => [];

  @override
  Future<Map<String, dynamic>> dashboard() async => {
    'invites': hasInvite
        ? [
            {
              'id': 'invite',
              'name': 'Library group',
              'expires_at': '2026-12-25T12:00:00Z',
            },
          ]
        : [],
    'connections': hasRequest
        ? [
            {
              'requester': 'friend',
              'recipient': 'me',
              'status': 'pending',
              'other_name': 'Aina',
            },
          ]
        : [],
    'circles': empty
        ? []
        : [
            {
              'id': 'circle',
              'name': 'Campus friends',
              'owner_id': 'me',
              'manageable': true,
            },
          ],
    'plans': [],
    'blocks': [],
  };
  @override
  Stream<T> watch<T>(Future<T> Function() query) async* {
    yield await query();
    yield* changes.stream.asyncMap((_) => query());
  }

  @override
  Future<Map<String, dynamic>> action(
    String action, [
    Map<String, dynamic> data = const {},
  ]) async {
    actions.add(action);
    hasRequest = false;
    changes.add(null);
    return {};
  }
}

void main() {
  testWidgets(
    'Community lists chats and groups, filters names and opens a chat',
    (tester) async {
      final service = CommunityFixture()
        ..withDirectChat = true
        ..hasRequest = false;
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await service.changes.close();
      });
      await tester.pumpWidget(
        MaterialApp(
          theme: KhidmaTheme.light(),
          home: CommunityPage(service: service),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Aina'), findsOneWidget);
      expect(find.text('Campus friends'), findsOneWidget);
      expect(find.text('See you at the library'), findsOneWidget);
      expect(find.text('Your network'), findsNothing);
      expect(find.text('Following & reviews'), findsNothing);
      expect(find.text('Find people'), findsNothing);
      await tester.enterText(find.byType(TextField), 'aina');
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(find.text('Existing chats'), findsOneWidget);
      expect(find.text('Start a new chat'), findsOneWidget);
      expect(find.text('Aina'), findsOneWidget);
      expect(find.text('Aina New'), findsOneWidget);
      expect(find.text('Campus friends'), findsNothing);
      await tester.tap(find.text('Aina'));
      await tester.pumpAndSettle();
      final chat = tester.widget<CampusConversationPage>(
        find.byType(CampusConversationPage),
      );
      expect(chat.peerId, 'friend');
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Clear search'));
      await tester.pumpAndSettle();
      expect(find.text('Campus friends'), findsOneWidget);
      await tester.tap(find.text('Campus friends'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<CampusConversationPage>(find.byType(CampusConversationPage))
            .circleId,
        'circle',
      );
      expect(find.byTooltip('Group info'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'Only group invitations appear; legacy Connect requests are hidden',
    (tester) async {
      final service = CommunityFixture()..hasInvite = true;
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await service.changes.close();
      });
      await tester.pumpWidget(
        MaterialApp(
          theme: KhidmaTheme.light(),
          home: CommunityPage(service: service),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Campus friends'), findsOneWidget);
      expect(find.text('Aina'), findsNothing);
      expect(find.text('Connection request'), findsNothing);
      await tester.tap(find.text('Group invitations'));
      await tester.pumpAndSettle();
      expect(find.text('Library group'), findsOneWidget);
      expect(service.actions, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('create circle remains available from the empty community', (
    tester,
  ) async {
    final service = CommunityFixture()
      ..hasRequest = false
      ..empty = true;
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await service.changes.close();
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: KhidmaTheme.light(),
        home: CommunityPage(service: service),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('No chats yet'), findsOneWidget);
    await tester.tap(find.byTooltip('New group'));
    await tester.pumpAndSettle();
    expect(find.text('Create group'), findsNWidgets(2));
    expect(find.text('Group name'), findsOneWidget);
    expect(service.actions, isEmpty);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
    'community fits narrow large-text screens including group invitations',
    (tester) async {
      tester.view.physicalSize = const Size(320, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final service = CommunityFixture()..hasInvite = true;
      final attention = AttentionFixture({'invites': 1});
      addTearDown(attention.changes.close);
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await service.changes.close();
      });
      await tester.pumpWidget(
        MaterialApp(
          theme: KhidmaTheme.light(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.8)),
            child: child!,
          ),
          home: CommunityPage(service: service, attentionService: attention),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(
        find.text('Group invitations'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      final inviteBadge = find.ancestor(
        of: find.byIcon(Icons.mail_outline_rounded),
        matching: find.byType(AttentionBadge),
      );
      expect(tester.widget<AttentionBadge>(inviteBadge).count, 1);
      await tester.tap(find.text('Group invitations'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(tester.widget<AttentionBadge>(inviteBadge).count, 0);
    },
  );
}
