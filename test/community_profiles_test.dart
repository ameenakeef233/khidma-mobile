import 'package:supabase_flutter/supabase_flutter.dart';

import 'profile_marketplace_polish_test.dart'
    show initializePolishBackend, polishWidgets;

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fyptest/models/shared_resource.dart';
import 'package:fyptest/models/unified_conversation.dart';
import 'package:fyptest/navigation/service_chat_navigation.dart';
import 'package:fyptest/pages/community_page.dart';
import 'package:fyptest/pages/public_profile_page.dart';
import 'package:fyptest/pages/social_page.dart';
import 'package:fyptest/pages/chat_page.dart';
import 'package:fyptest/pages/carpool_chat_page.dart';
import 'package:fyptest/pages/delivery_chat_page.dart';
import 'package:fyptest/pages/marketplace_chat_page.dart';
import 'package:fyptest/widgets/chat_thread.dart';
import 'package:fyptest/widgets/khidma_theme.dart';
import 'package:fyptest/widgets/profile_identity_header.dart';
import 'package:fyptest/widgets/notifications_button.dart';

import 'community_polish_test.dart' show CommunityFixture;
import 'social_reputation_test.dart' show SocialFixture;

class ProfileCampus extends CommunityFixture {
  String? status;
  final followSearches = <String>[];
  @override
  Future<List<Map<String, dynamic>>> mutualPeople([String search = '']) async {
    followSearches.add(search);
    return [
      {'id': 'friend', 'name': 'Aina', 'role': 2},
    ];
  }

  bool incoming = false,
      unavailable = false,
      failServices = false,
      mutual = false;
  ProfileCampus() {
    hasRequest = false;
  }
  @override
  Future<Map<String, dynamic>?> preview(SharedResource resource) async =>
      unavailable
      ? null
      : {'title': 'Aina', 'detail': 'Campus driver', 'avatar_url': null};
  @override
  Future<Map<String, dynamic>> dashboard() async => {
    ...await super.dashboard(),
    'mutuals': [
      if (mutual) {'id': 'friend', 'name': 'Aina'},
    ],
    'connections': [
      if (status != null)
        {
          'requester': incoming ? 'friend' : 'me',
          'recipient': incoming ? 'me' : 'friend',
          'status': status,
        },
    ],
  };
  @override
  Future<List<Map<String, dynamic>>> inbox() async {
    if (failServices) throw StateError('offline');
    return [
      {
        'peer_id': 'friend',
        'title': 'Aina',
        'preview': 'Latest delivery update',
        'time': '2026-12-17T12:00:00Z',
        'unread': 2,
      },
    ];
  }

  @override
  Future<Map<String, dynamic>> action(
    String action, [
    Map<String, dynamic> data = const {},
  ]) async {
    actions.add(action);
    if (action == 'connect') {
      status = 'pending';
    }
    if (action == 'accept_connection') {
      status = 'accepted';
    }
    if (action == 'decline_connection') {
      status = 'declined';
    }
    changes.add(null);
    return {};
  }
}

class PeopleFixture extends SocialFixture {
  final searches = <(String, int)>[];
  @override
  Future<Map<String, dynamic>> people({
    String search = '',
    String scope = 'all',
    String? owner,
    int offset = 0,
  }) async {
    searches.add((search, offset));
    return {
      'people': search.toLowerCase() == 'nobody'
          ? []
          : [
              {
                'id': 'friend',
                'name': 'Aina',
                'is_driver': true,
                'rating': 4.8,
                'review_count': 20,
                'is_following': following,
              },
            ],
      'has_more': search.isEmpty && offset == 0,
    };
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(initializePolishBackend);
  tearDownAll(() => Supabase.instance.dispose());
  Future<void> mount(
    WidgetTester tester,
    Widget page, {
    bool narrow = false,
  }) async {
    if (narrow) {
      tester.view.physicalSize = const Size(320, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
    }
    await tester.pumpWidget(
      MaterialApp(
        theme: KhidmaTheme.light(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(narrow ? 1.8 : 1)),
          child: child!,
        ),
        home: page,
      ),
    );
    await tester.pumpAndSettle();
  }

  void clean(
    WidgetTester tester,
    ProfileCampus campus, [
    SocialFixture? social,
  ]) {
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await campus.changes.close();
      if (social != null) await social.updates.events.close();
    });
  }

  Future<void> reveal(WidgetTester tester, String text) async {
    final scrollable = find
        .descendant(
          of: find.byType(ListView).first,
          matching: find.byType(Scrollable),
        )
        .first;
    tester.state<ScrollableState>(scrollable).position.jumpTo(0);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text(text).hitTestable(),
      180,
      scrollable: scrollable,
    );
    await tester.pumpAndSettle();
  }

  polishWidgets(
    'Direct chat name opens the correct public profile and returns to the draft',
    (tester) async {
      final campus = ProfileCampus();
      final social = SocialFixture();
      clean(tester, campus, social);
      await mount(
        tester,
        CampusConversationPage(
          peerId: 'friend',
          title: 'Aina',
          service: campus,
          socialService: social,
        ),
      );
      await tester.enterText(find.byType(TextField), 'See you soon');
      await tester.tap(find.byTooltip('View profile'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<PublicProfilePage>(find.byType(PublicProfilePage)).userId,
        'friend',
      );
      expect(find.text('Aina'), findsOneWidget);
      expect(find.text('Connect'), findsNothing);
      expect(find.text('Follow'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('See you soon'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  polishWidgets('Group sender name opens the sender account', (tester) async {
    String? opened;
    await mount(
      tester,
      Scaffold(
        body: CampusMessage(
          message: const {
            'sender_id': 'friend',
            'sender_name': 'Aina',
            'body': 'Hello',
            'created_at': '2026-12-17T04:00:00Z',
          },
          mine: false,
          circle: true,
          onOpenProfile: (id) => opened = id,
        ),
      ),
    );
    await tester.tap(find.text('Aina'));
    expect(opened, 'friend');
    expect(tester.takeException(), isNull);
  });

  polishWidgets('Service chat header exposes the person profile', (
    tester,
  ) async {
    await mount(
      tester,
      ChatThread(
        title: 'Aina',
        peerId: 'friend',
        stream: Stream.value(const []),
        onSendText: (_) async {},
        onSendImage: (File _) async {},
      ),
    );
    expect(find.byTooltip('View profile'), findsOneWidget);
    expect(find.text('Tap to view profile'), findsOneWidget);
  });

  for (final narrow in [false, true]) {
    polishWidgets(
      'Profile combines identity, counts and messaging without invitations ($narrow)',
      (tester) async {
        final campus = ProfileCampus()
          ..status = 'pending'
          ..incoming = true;
        final social = SocialFixture();
        clean(tester, campus, social);
        await mount(
          tester,
          PublicProfilePage(
            userId: 'friend',
            service: campus,
            socialService: social,
          ),
          narrow: narrow,
        );
        expect(find.text('Connect'), findsNothing);
        expect(find.text('Accept request'), findsNothing);
        expect(find.text('Follow'), findsOneWidget);
        await reveal(tester, 'Message');
        expect(
          tester
              .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Message'),
              )
              .onPressed,
          isNotNull,
        );
        await reveal(tester, 'Follow');
        await tester.tap(find.text('Follow'));
        await tester.pumpAndSettle();
        expect(social.followActions, [true]);
        expect(campus.actions, isEmpty);
        await reveal(tester, 'Message');
        expect(find.text('Message'), findsOneWidget);
        expect(find.text('Invite to group'), findsNothing);
        expect(find.text('Followers'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(ProfileIdentityHeader),
            matching: find.text('Message'),
          ),
          findsOneWidget,
        );
        await reveal(tester, 'Friendly and punctual');
        expect(find.text('Reviews & feedback'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
  polishWidgets(
    'Unfollowing keeps messaging and feedback without group invitations',
    (tester) async {
      final campus = ProfileCampus()..mutual = true;
      final social = SocialFixture()..following = true;
      clean(tester, campus, social);
      await mount(
        tester,
        PublicProfilePage(
          userId: 'friend',
          service: campus,
          socialService: social,
        ),
      );
      expect(find.text('Invite to group'), findsNothing);
      final action = find.widgetWithText(OutlinedButton, 'Following');
      await tester.ensureVisible(action);
      await tester.pumpAndSettle();
      campus.mutual = false;
      await tester.tap(action);
      await tester.pumpAndSettle();
      expect(social.followActions, [false]);
      expect(campus.actions, isEmpty);
      await reveal(tester, 'Follow');
      expect(find.text('Invite to group'), findsNothing);
      await reveal(tester, 'Message');
      expect(find.text('Message'), findsOneWidget);
      await reveal(tester, 'Friendly and punctual');
      expect(tester.takeException(), isNull);
    },
  );
  polishWidgets('An unfollowed profile opens chat directly with no approval', (
    tester,
  ) async {
    final campus = ProfileCampus()
      ..status = 'pending'
      ..incoming = true;
    final social = SocialFixture();
    clean(tester, campus, social);
    await mount(
      tester,
      PublicProfilePage(
        userId: 'friend',
        service: campus,
        socialService: social,
      ),
    );
    expect(find.text('Accept request'), findsNothing);
    expect(find.text('Connect'), findsNothing);
    await reveal(tester, 'Message');
    await tester.tap(find.text('Message'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<CampusConversationPage>(find.byType(CampusConversationPage))
          .peerId,
      'friend',
    );
    expect(campus.actions, isEmpty);
    expect(tester.takeException(), isNull);
  });
  polishWidgets('Group invite picker starts from mutual followers only', (
    tester,
  ) async {
    final campus = ProfileCampus();
    clean(tester, campus);
    String? selected;
    await mount(
      tester,
      Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => CampusPeoplePage(
                  service: campus,
                  onSelect: (id) => selected = id,
                ),
              ),
            ),
            child: const Text('Open invite picker'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open invite picker'));
    await tester.pumpAndSettle();
    expect(campus.followSearches, ['']);
    expect(find.text('Invite mutual followers'), findsOneWidget);
    await tester.tap(find.text('Aina'));
    await tester.pumpAndSettle();
    expect(selected, 'friend');
    expect(find.text('Open invite picker'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  polishWidgets(
    'Unavailable profiles do not show connection or follow actions',
    (tester) async {
      final campus = ProfileCampus()..unavailable = true;
      clean(tester, campus);
      await mount(tester, PublicProfilePage(userId: 'friend', service: campus));
      expect(find.text('Profile unavailable'), findsOneWidget);
      expect(find.text('Connect'), findsNothing);
      expect(find.text('Follow'), findsNothing);
    },
  );

  polishWidgets(
    'Discover searches after typing, resets pagination, and clears empty results',
    (tester) async {
      final social = PeopleFixture();
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await social.updates.events.close();
      });
      await mount(tester, SocialPeoplePage(service: social));
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(social.searches.last.$2, 30);
      await tester.enterText(find.byType(TextField), 'nobody');
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(social.searches.last, ('nobody', 0));
      expect(find.text('No people found'), findsOneWidget);
      await tester.tap(find.byTooltip('Clear search'));
      await tester.pumpAndSettle();
      expect(find.text('Aina'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  polishWidgets(
    'Discover people cards fit large text and open the detailed profile',
    (tester) async {
      final campus = ProfileCampus();
      final social = PeopleFixture();
      clean(tester, campus, social);
      await mount(
        tester,
        SocialPeoplePage(service: social, campusService: campus),
        narrow: true,
      );
      await reveal(tester, 'View profile');
      await tester.tap(find.text('View profile'));
      await tester.pumpAndSettle();
      expect(find.byType(PublicProfilePage), findsOneWidget);
      expect(find.text('Aina'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  polishWidgets(
    'Community shows one person row and empty groups, with a separate notification button',
    (tester) async {
      final campus = ProfileCampus();
      clean(tester, campus);
      await mount(tester, CommunityPage(service: campus));
      expect(find.text('Aina'), findsOneWidget);
      expect(find.text('Latest delivery update'), findsOneWidget);
      expect(find.text('Campus friends'), findsOneWidget);
      expect(find.text('Private ride'), findsNothing);
      expect(find.byType(NotificationsButton), findsOneWidget);
      expect(find.text('Inbox'), findsNothing);
      await tester.enterText(find.byType(TextField), 'Aina');
      await tester.pumpAndSettle();
      expect(find.text('Aina'), findsNWidgets(2));
      expect(find.text('Campus friends'), findsNothing);
      await tester.tap(find.text('Aina').last);
      await tester.pumpAndSettle();
      final chat = tester.widget<CampusConversationPage>(
        find.byType(CampusConversationPage),
      );
      expect(chat.peerId, 'friend');
      expect(chat.initialContext, isNull);
    },
  );

  polishWidgets(
    'A failed unified chat feed keeps groups and recovers via retry',
    (tester) async {
      final campus = ProfileCampus()..failServices = true;
      clean(tester, campus);
      await mount(tester, CommunityPage(service: campus));
      expect(find.text('Campus friends'), findsOneWidget);
      expect(find.text('Retry chats'), findsOneWidget);
      campus.failServices = false;
      await tester.tap(find.text('Retry chats'));
      await tester.pumpAndSettle();
      expect(find.text('Aina'), findsOneWidget);
      expect(find.text('Retry chats'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  test('Each service chat type opens the corresponding screen and peer', () {
    for (final type in ['transport', 'carpool', 'delivery', 'marketplace']) {
      final page = serviceChatPage(
        UnifiedConversation(
          conversationId: 'job',
          sourceType: type,
          otherPartyId: 'friend',
        ),
        'Aina',
      );
      expect(page.runtimeType, switch (type) {
        'transport' => ChatPage,
        'carpool' => CarpoolChatPage,
        'delivery' => DeliveryChatPage,
        _ => MarketplaceChatPage,
      });
      expect((page as dynamic).otherPartyId, 'friend');
    }
  });
}
