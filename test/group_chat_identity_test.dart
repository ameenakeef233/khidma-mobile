import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:fyptest/pages/community_page.dart';
import 'package:fyptest/pages/public_profile_page.dart';
import 'package:fyptest/services/campus_service.dart';
import 'package:fyptest/widgets/community_identity.dart';
import 'package:fyptest/widgets/khidma_theme.dart';

import 'carpool_service_test.dart' show clientFor;
import 'community_profiles_test.dart' show ProfileCampus;
import 'profile_marketplace_polish_test.dart'
    show initializePolishBackend, polishWidgets;
import 'social_reputation_test.dart' show SocialFixture;

class GroupChatFixture extends ProfileCampus {
  final history = <Map<String, dynamic>>[];
  @override
  Future<Map<String, dynamic>?> groupIdentity(String id) async => {
    'name': 'Campus friends',
    'image_url': null,
  };
  @override
  Future<List<Map<String, dynamic>>> messages({
    String? circleId,
    String? peerId,
    Map<String, dynamic>? before,
  }) async => history;
}

Map<String, dynamic> groupMessage(
  String id,
  String sender,
  String name,
  String body, {
  DateTime? at,
}) => {
  'id': id,
  'sender_id': sender,
  'sender_name': name,
  'body': body,
  'created_at': (at ?? DateTime.now()).toUtc().toIso8601String(),
};

void main() {
  setUpAll(() async {
    await initializePolishBackend();
    if (Platform.environment['KHIDMA_GROUP_CHAT_PREVIEW'] != null) {
      final loader = FontLoader('GroupChatPreview')
        ..addFont(
          File('/System/Library/Fonts/Supplemental/Arial.ttf')
              .readAsBytes()
              .then((bytes) => ByteData.sublistView(bytes)),
        );
      await loader.load();
    }
  });
  tearDownAll(() => Supabase.instance.dispose());
  final preview = GlobalKey();
  Future<void> mount(
    WidgetTester tester,
    Widget child, {
    bool large = false,
    bool dark = false,
  }) async {
    tester.view.physicalSize = Size(large ? 320 : 390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var theme = dark ? KhidmaTheme.dark() : KhidmaTheme.light();
    if (Platform.environment['KHIDMA_GROUP_CHAT_PREVIEW'] != null) {
      theme = theme.copyWith(
        textTheme: theme.textTheme.apply(fontFamily: 'GroupChatPreview'),
        primaryTextTheme: theme.primaryTextTheme.apply(
          fontFamily: 'GroupChatPreview',
        ),
      );
    }
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(large ? 1.8 : 1)),
          child: RepaintBoundary(key: preview, child: child!),
        ),
        home: child,
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> savePreview(WidgetTester tester, String suffix) async {
    final path = Platform.environment['KHIDMA_GROUP_CHAT_PREVIEW'];
    if (path == null) return;
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(preview),
    );
    await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 2);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      await File('$path-$suffix.png').writeAsBytes(data!.buffer.asUint8List());
      image.dispose();
    });
  }

  polishWidgets(
    'sender name and avatar open the same correct account for each group member',
    (tester) async {
      final opened = <String>[];
      await mount(
        tester,
        Scaffold(
          body: ListView(
            children: [
              for (final data in [
                groupMessage('aina', 'friend', 'Aina', 'Meet at the library?'),
                groupMessage('zaki', 'other', 'Zaki', 'I will be there.'),
              ])
                CampusMessage(
                  message: data,
                  mine: false,
                  circle: true,
                  onOpenProfile: opened.add,
                ),
              CampusMessage(
                message: groupMessage('mine', 'me', 'Amir', 'See you there.'),
                mine: true,
                circle: true,
              ),
            ],
          ),
        ),
      );
      for (final id in ['aina', 'zaki']) {
        await tester.tap(find.byKey(ValueKey('group-sender-name-$id')));
        await tester.tap(find.byKey(ValueKey('group-sender-avatar-$id')));
      }
      expect(opened, ['friend', 'friend', 'other', 'other']);
      expect(find.text('Amir'), findsNothing);
      expect(
        find.byKey(const ValueKey('group-sender-avatar-mine')),
        findsNothing,
      );
      final incoming = tester.getRect(
        find.byKey(const ValueKey('group-message-bubble-aina')),
      );
      final outgoing = tester.getRect(
        find.byKey(const ValueKey('group-message-bubble-mine')),
      );
      expect(incoming.left, greaterThan(44));
      expect(outgoing.right, greaterThan(incoming.right));
      expect(tester.takeException(), isNull);
    },
  );

  polishWidgets(
    'group profile navigation preserves the chat and the unsent draft',
    (tester) async {
      final campus = GroupChatFixture()
        ..history.add(
          groupMessage('hello', 'friend', 'Aina', 'Hello everyone'),
        );
      final social = SocialFixture();
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await campus.changes.close();
        await social.updates.events.close();
      });
      await mount(
        tester,
        CampusConversationPage(
          circleId: 'group',
          title: 'Campus friends',
          service: campus,
          socialService: social,
        ),
      );
      await tester.enterText(find.byType(TextField), 'I am on my way');
      tester.testTextInput.hide();
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      for (final target in ['name', 'avatar']) {
        await tester.tap(find.byKey(ValueKey('group-sender-$target-hello')));
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<PublicProfilePage>(find.byType(PublicProfilePage))
              .userId,
          'friend',
        );
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(find.text('I am on my way'), findsOneWidget);
        expect(find.text('Hello everyone'), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    },
  );

  for (final dark in [false, true]) {
    polishWidgets(
      'group messages fit long names, captions and large text ($dark)',
      (tester) async {
        final opened = <String>[];
        await mount(
          tester,
          Scaffold(
            body: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                CampusMessage(
                  message: groupMessage(
                    'long',
                    'friend',
                    'Aina Nur Aisyah binti Abdul Rahman',
                    'Let’s meet at the library entrance on level 2. I will wait next to the lift.',
                  ),
                  mine: false,
                  circle: true,
                  onOpenProfile: opened.add,
                ),
                CampusMessage(
                  message: {
                    ...groupMessage(
                      'photo',
                      'other',
                      'Zaki',
                      'This is the entrance',
                    ),
                    'image_unavailable': true,
                  },
                  mine: false,
                  circle: true,
                  onOpenProfile: opened.add,
                ),
                CampusMessage(
                  message: groupMessage(
                    'mine',
                    'me',
                    'Amir',
                    'Okay, see you in ten minutes!',
                  ),
                  mine: true,
                  circle: true,
                ),
              ],
            ),
          ),
          large: true,
          dark: dark,
        );
        await tester.tap(
          find.byKey(const ValueKey('group-sender-avatar-long')),
        );
        expect(opened, ['friend']);
        expect(find.text('Photo unavailable'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await savePreview(tester, dark ? 'dark-large' : 'light-large');
      },
    );
  }

  polishWidgets(
    'missing sender photos fall back to initials and deleted accounts cannot be opened',
    (tester) async {
      final opened = <String>[];
      await mount(
        tester,
        Scaffold(
          body: ListView(
            children: [
              CampusMessage(
                message: {
                  ...groupMessage('broken', 'friend', 'Aina Nur', 'Hello'),
                  'sender_avatar_url': 'https://qa.invalid/missing-avatar.png',
                },
                mine: false,
                circle: true,
                onOpenProfile: opened.add,
              ),
              CampusMessage(
                message: {
                  'id': 'deleted',
                  'sender_id': null,
                  'body': 'An earlier message',
                },
                mine: false,
                circle: true,
                onOpenProfile: opened.add,
              ),
            ],
          ),
        ),
      );
      final avatar = tester.widget<CommunityAvatar>(
        find.byType(CommunityAvatar).first,
      );
      expect(avatar.url, 'https://qa.invalid/missing-avatar.png');
      expect(find.text('AN'), findsOneWidget);
      expect(find.text('Former member'), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey('group-sender-avatar-deleted')),
      );
      await tester.tap(find.byKey(const ValueKey('group-sender-name-deleted')));
      expect(opened, isEmpty);
      await tester.tap(
        find.byKey(const ValueKey('group-sender-avatar-broken')),
      );
      expect(opened, ['friend']);
      expect(tester.takeException(), isNull);
    },
  );

  polishWidgets(
    'group day dividers separate days while bubbles show time only',
    (tester) async {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day, 10);
      final yesterday = DateTime(now.year, now.month, now.day - 1, 18);
      final campus = GroupChatFixture()
        ..history.addAll([
          groupMessage(
            'latest',
            'me',
            'Amir',
            'I’m at the library now.',
            at: today.add(const Duration(minutes: 5)),
          ),
          groupMessage(
            'morning',
            'friend',
            'Aina',
            'See you at ten!',
            at: today,
          ),
          groupMessage(
            'old',
            'other',
            'Zaki',
            'Let’s meet tomorrow.',
            at: yesterday,
          ),
        ]);
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await campus.changes.close();
      });
      await mount(
        tester,
        CampusConversationPage(
          circleId: 'group',
          title: 'Campus friends',
          service: campus,
        ),
      );
      expect(find.text('Today'), findsOneWidget);
      expect(find.text('Yesterday'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Yesterday')).dy,
        lessThan(tester.getTopLeft(find.text('Let’s meet tomorrow.')).dy),
      );
      expect(
        tester.getTopLeft(find.text('Today')).dy,
        lessThan(tester.getTopLeft(find.text('See you at ten!')).dy),
      );
      expect(tester.takeException(), isNull);
      await savePreview(tester, 'conversation');
    },
  );

  test('group thread carries sender identity and the original pagination cursor in one request', () async {
    final requests = <http.Request>[];
    final row = {
      ...groupMessage('new', 'friend', 'Aina', 'Hello'),
      'sender_avatar_url': 'https://qa.invalid/aina.png',
    };
    final client = await clientFor((request) async {
      requests.add(request);
      return http.Response(
        jsonEncode([row]),
        200,
        request: request,
        headers: {'content-type': 'application/json'},
      );
    });
    addTearDown(client.dispose);
    final rows = await CampusService(client: client).messages(
      circleId: 'group',
      before: {'id': 'older', 'created_at': '2026-12-17T10:00:00Z'},
    );
    expect(rows.single['sender_name'], 'Aina');
    expect(rows.single['sender_avatar_url'], 'https://qa.invalid/aina.png');
    expect(requests, hasLength(1));
    expect(requests.single.url.path, '/rest/v1/rpc/campus_thread');
    expect(jsonDecode(requests.single.body), {
      'p_circle': 'group',
      'p_peer': null,
      'p_before': '2026-12-17T10:00:00Z',
      'p_before_id': 'older',
    });
  });
}
