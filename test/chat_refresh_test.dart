import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fyptest/pages/community_page.dart';

import 'community_polish_test.dart' show CommunityFixture;

import 'package:fyptest/pages/homepage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class RecoveringChats extends CommunityFixture {
  int calls = 0;
  @override
  Future<List<Map<String, dynamic>>> inbox() async {
    if (++calls <= 2) throw AuthRetryableFetchException();
    return [
      {
        'peer_id': 'driver',
        'title': 'Aina',
        'preview': 'Meet at gate',
        'unread': 0,
      },
    ];
  }
}

void main() {
  test(
    'temporary refresh errors preserve the subscription through sign-out',
    () async {
      final source = StreamController<AuthState>();
      final events = homeAuthEvents(source.stream)
          .map((state) => state.event)
          .toList();
      source.add(const AuthState(AuthChangeEvent.signedIn, null));
      source.addError(AuthRetryableFetchException());
      source.addError(AuthRetryableFetchException());
      source.add(const AuthState(AuthChangeEvent.tokenRefreshed, null));
      source.add(const AuthState(AuthChangeEvent.signedOut, null));
      await source.close();
      expect(await events, [
        AuthChangeEvent.signedIn,
        AuthChangeEvent.tokenRefreshed,
        AuthChangeEvent.signedOut,
      ]);
    },
  );

  testWidgets(
    'booking tile paints and accepts ink after failed refresh and retry',
    (tester) async {
      final service = RecoveringChats()
        ..empty = true
        ..hasRequest = false;
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await service.changes.close();
      });
      await tester.pumpWidget(
        MaterialApp(home: CommunityPage(service: service)),
      );
      await tester.pumpAndSettle();
      for (var i = 0; i < 2; i++) {
        await tester.tap(find.text('Retry chats'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
      expect(find.text('Aina'), findsOneWidget);
      final gesture = await tester.startGesture(
        tester.getCenter(find.text('Meet at gate')),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.takeException(), isNull);
      await gesture.cancel();
      await tester.pumpAndSettle();
    },
  );
}
