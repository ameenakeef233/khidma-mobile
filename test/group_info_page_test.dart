import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:fyptest/pages/community_page.dart';
import 'package:fyptest/pages/create_group_page.dart';
import 'package:fyptest/services/campus_service.dart';
import 'package:fyptest/widgets/khidma_theme.dart';

import 'carpool_service_test.dart' show clientFor;
import 'community_polish_test.dart' show CommunityFixture;

class GroupInfoFixture extends CommunityFixture {
  String currentUser = 'me';
  bool failSave = false;
  final edits = <(String, String)>[];
  final mutations = <(String, Map<String, dynamic>)>[];
  final data = <String, dynamic>{
    'name': 'Campus friends',
    'owner_id': 'me',
    'description': 'A place to plan our next campus trip.',
    'image_url': null,
    'created_at': '2026-12-17T12:00:00Z',
    'members': <Map<String, dynamic>>[
      {'user_id': 'me', 'name': 'Amir', 'role': 'admin'},
      {'user_id': 'admin', 'name': 'Zaki', 'role': 'admin'},
      {'user_id': 'friend', 'name': 'Aina', 'role': 'member'},
    ],
    'plans': [],
    'invites': [],
  };
  @override
  String get userId => currentUser;
  @override
  Future<Map<String, dynamic>> circle(String id) async => data;
  @override
  Future<void> updateGroupField(String id, String field, String value) async {
    edits.add((field, value));
    if (failSave) throw const GroupException('Please try again.');
    data[field] = value;
    notifyChanges();
  }

  @override
  Future<void> groupAction(
    String actionName,
    Map<String, dynamic> payload,
  ) async {
    mutations.add((actionName, payload));
    if (actionName == 'remove_member') {
      (data['members'] as List).removeWhere(
        (m) => m['user_id'] == payload['user_id'],
      );
    }
    notifyChanges();
  }

  @override
  Future<void> setGroupPhoto(String id, String? imageUrl) async {
    data['image_url'] = imageUrl;
    mutations.add(('photo', {'id': id, 'image_url': imageUrl}));
    notifyChanges();
  }

  @override
  Future<String?> groupPhotoUrl(String? reference) async => null;
  @override
  Future<List<Map<String, dynamic>>> mutualPeople([String search = '']) async =>
      [
        {'id': 'friend', 'name': 'Aina'},
        {'id': 'new', 'name': 'Farah'},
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
    mutations.add(('add', {'id': id, 'members': members, 'create': create}));
    for (final member in members) {
      (data['members'] as List).add({
        'user_id': member,
        'name': 'Farah',
        'role': 'member',
      });
    }
    notifyChanges();
  }
}

void main() {
  Future<void> mount(
    WidgetTester tester,
    GroupInfoFixture service, {
    bool large = false,
  }) async {
    if (large) {
      tester.view.physicalSize = const Size(320, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
    }
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await service.changes.close();
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: large ? KhidmaTheme.dark() : KhidmaTheme.light(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(large ? 1.8 : 1)),
          child: child!,
        ),
        home: CirclePage(id: 'group', service: service),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> reveal(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(
      finder,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
  }

  Future<void> openMember(WidgetTester tester, String id) async {
    final tile = find.byKey(ValueKey('group-member-$id'));
    await reveal(tester, tile);
    await tester.tap(tile);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'owner can edit each field independently and failed saves keep the draft',
    (tester) async {
      final service = GroupInfoFixture()..failSave = true;
      await mount(tester, service);
      await tester.tap(find.byTooltip('Edit group name'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), 'Library friends');
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();
      expect(find.text('Please try again.'), findsOneWidget);
      expect(find.text('Library friends'), findsOneWidget);
      expect(service.data['name'], 'Campus friends');
      service.failSave = false;
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();
      expect(find.byType(TextFormField), findsNothing);
      expect(find.text('Library friends'), findsOneWidget);
      expect(
        service.data['description'],
        'A place to plan our next campus trip.',
      );
      await reveal(tester, find.byTooltip('Edit group description'));
      await tester.tap(find.byTooltip('Edit group description'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), 'Meet by the library');
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();
      expect(service.edits.last, ('description', 'Meet by the library'));
      expect(service.data['name'], 'Library friends');
      expect(find.text('Meet by the library'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  for (final user in ['admin', 'friend']) {
    testWidgets('$user sees only permitted group and member controls', (
      tester,
    ) async {
      final service = GroupInfoFixture()..currentUser = user;
      await mount(tester, service);
      expect(
        find.byTooltip('Edit group name'),
        user == 'admin' ? findsOneWidget : findsNothing,
      );
      expect(
        find.text('Add members'),
        user == 'admin' ? findsOneWidget : findsNothing,
      );
      await openMember(tester, user == 'admin' ? 'me' : 'admin');
      expect(find.text('View profile'), findsOneWidget);
      expect(find.text('Message'), findsOneWidget);
      expect(find.text('Remove from group'), findsNothing);
      expect(find.text('Transfer ownership'), findsNothing);
      expect(find.text('Dismiss as admin'), findsNothing);
      expect(service.mutations, isEmpty);
    });
  }

  testWidgets('owner member actions require confirmation before removal', (
    tester,
  ) async {
    final service = GroupInfoFixture();
    await mount(tester, service);
    await openMember(tester, 'friend');
    expect(find.text('Make group admin'), findsOneWidget);
    expect(find.text('Transfer ownership'), findsOneWidget);
    await tester.tap(find.text('Remove from group'));
    await tester.pumpAndSettle();
    expect(service.mutations, isEmpty);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(service.mutations, isEmpty);
    await openMember(tester, 'friend');
    await tester.tap(find.text('Remove from group'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(service.mutations.single.$1, 'remove_member');
    expect(service.mutations.single.$2, {
      'circle_id': 'group',
      'user_id': 'friend',
    });
    expect(find.byKey(const ValueKey('group-member-friend')), findsNothing);
    expect(find.text('2 members'), findsOneWidget);
  });

  testWidgets(
    'add members lists mutual followers only and excludes existing members',
    (tester) async {
      final service = GroupInfoFixture();
      await mount(tester, service);
      await tester.tap(find.text('Add members'));
      await tester.pumpAndSettle();
      expect(find.byType(CreateGroupPage), findsOneWidget);
      expect(find.text('Aina'), findsNothing);
      await reveal(tester, find.text('Farah'));
      await tester.tap(find.text('Farah'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('save-group')));
      await tester.pumpAndSettle();
      expect(service.mutations.single.$1, 'add');
      expect(service.mutations.single.$2, {
        'id': 'group',
        'members': ['new'],
        'create': false,
      });
      expect(find.byType(CreateGroupPage), findsNothing);
      expect(find.text('4 members'), findsOneWidget);
    },
  );

  testWidgets('photo options support view, gallery, camera and removal', (
    tester,
  ) async {
    final service = GroupInfoFixture()
      ..data['image_url'] = 'campus-group:me/group/photo.png';
    await mount(tester, service);
    await tester.tap(find.byTooltip('Edit group photo'));
    await tester.pumpAndSettle();
    for (final label in [
      'View photo',
      'Choose from gallery',
      'Take a photo',
      'Remove photo',
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    await tester.tap(find.text('Remove photo'));
    await tester.pumpAndSettle();
    expect(service.data['image_url'], isNull);
    expect(service.mutations.single.$1, 'photo');
  });

  testWidgets(
    'member search and long descriptions fit narrow screens with large text',
    (tester) async {
      final service = GroupInfoFixture();
      service.data['description'] = List.filled(
        8,
        'Meet on campus by the library.',
      ).join('\n');
      (service.data['members'] as List<Map<String, dynamic>>).addAll([
        for (var i = 0; i < 4; i++)
          {'user_id': 'extra$i', 'name': 'Student $i', 'role': 'member'},
      ]);
      await mount(tester, service, large: true);
      await reveal(tester, find.text('Read more'));
      await tester.tap(find.text('Read more'));
      await tester.pumpAndSettle();
      expect(find.text('Show less'), findsOneWidget);
      await reveal(tester, find.byType(TextField));
      await tester.enterText(find.byType(TextField), 'Aina');
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('group-member-friend')), findsOneWidget);
      expect(find.byKey(const ValueKey('group-member-admin')), findsNothing);
      await tester.tap(find.byTooltip('Clear member search'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('group-member-me')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  test('group field service sends only the edited field and rejects unsupported writes', () async {
    final calls = <http.Request>[];
    final client = await clientFor((r) async {
      calls.add(r);
      return http.Response('', 204, request: r);
    });
    addTearDown(client.dispose);
    final service = CampusService(client: client);
    await service.updateGroupField('group', 'name', 'Study');
    expect(calls.single.url.path, '/rest/v1/rpc/campus_update_group_info');
    expect(jsonDecode(calls.single.body), {
      'p_id': 'group',
      'p_field': 'name',
      'p_value': 'Study',
    });
    await expectLater(
      service.updateGroupField('group', 'owner_id', 'stranger'),
      throwsA(isA<GroupException>()),
    );
    expect(calls, hasLength(1));
  });

  test(
    'group read batches member identities and preserves membership roles',
    () async {
      final calls = <http.Request>[];
      final client = await clientFor((r) async {
        calls.add(r);
        final body = switch (r.url.path.split('/').last) {
          'campus_circles' => {'name': 'Study', 'owner_id': 'owner'},
          'campus_members' => [
            {'user_id': 'owner', 'role': 'admin'},
            {'user_id': 'friend', 'role': 'member'},
          ],
          'profile_directory' => [
            {'id': 'owner', 'name': 'Amir', 'role': 1},
            {
              'id': 'friend',
              'name': 'Aina',
              'avatar_url': 'https://qa.invalid/photo.png',
              'role': 2,
            },
          ],
          _ => [],
        };
        return http.Response(
          jsonEncode(body),
          200,
          request: r,
          headers: {'content-type': 'application/json'},
        );
      });
      addTearDown(client.dispose);
      final data = await CampusService(client: client).circle('group');
      final members = data['members'] as List;
      expect(members[1]['name'], 'Aina');
      expect(members[1]['role'], 'member');
      expect(members[0]['role'], 'admin');
      expect(
        calls.where((r) => r.url.path.endsWith('/profile_directory')),
        hasLength(1),
      );
      expect(data['member_profiles_error'], isFalse);
    },
  );
}
