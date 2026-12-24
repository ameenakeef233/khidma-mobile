import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:fyptest/models/service_chat_context.dart';
import 'package:fyptest/pages/community_page.dart';
import 'package:fyptest/services/campus_service.dart';
import 'package:fyptest/pages/service_conversation_page.dart';
import 'package:fyptest/widgets/khidma_theme.dart';

import 'carpool_service_test.dart' show clientFor;
import 'community_polish_test.dart' show CommunityFixture;

const booking = ServiceChatContext(
  kind: 'transport',
  id: '12345678-0000-0000-0000-000000000001',
  targetId: '12345678-0000-0000-0000-000000000001',
  title: 'Kolej Tun Ali → Library',
  peerId: 'akif',
  peerName: 'Akif',
);

class PersonChatFixture extends CommunityFixture {
  final sent = <({String body, String id, ServiceChatContext? context})>[];
  final history = <Map<String, dynamic>>[];
  bool failNext = false;
  @override
  Future<ServiceChatContext> chatContext(String kind, String id) async =>
      booking;
  @override
  Future<List<Map<String, dynamic>>> messages({
    String? circleId,
    String? peerId,
    Map<String, dynamic>? before,
  }) async => history;
  @override
  Future<void> sendPersonMessage({
    required String peerId,
    required String body,
    required String clientId,
    ServiceChatContext? context,
    String? imageUrl,
  }) async {
    expect(peerId, 'akif');
    sent.add((body: body, id: clientId, context: context));
    if (failNext) {
      failNext = false;
      throw StateError('offline');
    }
    history.insert(0, {
      'id': clientId,
      'body': body,
      'sender_id': 'me',
      'created_at': '2026-12-19T10:00:00Z',
      if (context != null) ...{
        'service_kind': context.kind,
        'service_id': context.id,
        'service_title': context.title,
        'service_target_id': context.targetId,
      },
    });
    changes.add(null);
  }
}

void main() {
  Future<void> mount(
    WidgetTester tester,
    PersonChatFixture service,
    Widget page,
  ) async {
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await service.changes.close();
    });
    await tester.pumpWidget(
      MaterialApp(theme: KhidmaTheme.light(), home: page),
    );
    await tester.pumpAndSettle();
  }

  Future<void> send(WidgetTester tester, String body) async {
    await tester.enterText(find.byType(TextField), body);
    await tester.pump();
    await tester.tap(find.byTooltip('Send message'));
    await tester.pumpAndSettle();
  }

  testWidgets('Direct entry sends normal messages even with service history', (
    tester,
  ) async {
    final service = PersonChatFixture()
      ..history.add({
        'id': 'old',
        'body': 'Booking update',
        'sender_id': 'akif',
        'created_at': '2026-12-19T09:00:00Z',
        'service_kind': booking.kind,
        'service_id': booking.id,
        'service_title': booking.title,
        'service_target_id': booking.targetId,
      });
    await mount(
      tester,
      service,
      CampusConversationPage(peerId: 'akif', title: 'Akif', service: service),
    );
    expect(find.text('Private ride · Booking'), findsOneWidget);
    expect(find.byTooltip('Switch to normal chat'), findsNothing);
    await send(tester, 'Hello Akif');
    expect(service.sent.single.context, isNull);
    expect(find.text('Booking update'), findsOneWidget);
    expect(find.text('Hello Akif'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Service entry shares the same thread, labels messages and can switch to normal',
    (tester) async {
      final service = PersonChatFixture()
        ..history.add({
          'id': 'old',
          'body': 'Previous normal chat',
          'sender_id': 'akif',
          'created_at': '2026-12-18T09:00:00Z',
        });
      await mount(
        tester,
        service,
        ServiceConversationPage(
          kind: booking.kind,
          id: booking.id,
          service: service,
        ),
      );
      expect(find.text('Previous normal chat'), findsOneWidget);
      expect(service.sent, isEmpty);
      await send(tester, 'I am at the pickup');
      expect(service.sent.single.context?.id, booking.id);
      expect(find.text('Private ride · Booking'), findsNWidgets(2));
      await tester.tap(find.byTooltip('Switch to normal chat'));
      await tester.pumpAndSettle();
      await send(tester, 'How are you?');
      expect(service.sent.last.context, isNull);
      expect(find.text('Private ride · Booking'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Retry keeps a message id; editing a failed draft uses a new id',
    (tester) async {
      final service = PersonChatFixture()..failNext = true;
      await mount(
        tester,
        service,
        CampusConversationPage(peerId: 'akif', title: 'Akif', service: service),
      );
      await send(tester, 'Hello');
      expect(find.text('Hello'), findsOneWidget);
      await tester.tap(find.byTooltip('Send message'));
      await tester.pumpAndSettle();
      expect(service.sent[0].id, service.sent[1].id);
      service.failNext = true;
      await send(tester, 'Original draft');
      await send(tester, 'Edited draft');
      expect(service.sent[2].id, isNot(service.sent[3].id));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Service labels and composer fit a narrow screen with large text',
    (tester) async {
      tester.view.physicalSize = const Size(320, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final service = PersonChatFixture();
      await mount(
        tester,
        service,
        MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 740),
            textScaler: TextScaler.linear(1.8),
          ),
          child: CampusConversationPage(
            peerId: 'akif',
            title: 'Akif',
            service: service,
            initialContext: booking,
          ),
        ),
      );
      await send(tester, 'Pickup point confirmed');
      expect(service.sent.single.context?.kind, 'transport');
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'Personal RPC sends context only when selected and carries source cursor',
    () async {
      final calls = <http.Request>[];
      final client = await clientFor((r) async {
        calls.add(r);
        return http.Response(
          r.url.path.endsWith('campus_person_thread') ? '[]' : '"message-id"',
          200,
          request: r,
          headers: {'content-type': 'application/json'},
        );
      });
      addTearDown(client.dispose);
      final service = CampusService(client: client);
      await service.sendPersonMessage(
        peerId: 'akif',
        body: 'Normal',
        clientId: 'normal-id',
      );
      expect(jsonDecode(calls.last.body)['p_context_kind'], isNull);
      await service.sendPersonMessage(
        peerId: 'akif',
        body: 'Booking',
        clientId: 'service-id',
        context: booking,
      );
      expect(jsonDecode(calls.last.body)['p_context_kind'], 'transport');
      expect(jsonDecode(calls.last.body)['p_context_id'], booking.id);
      await service.messages(
        peerId: 'akif',
        before: {
          'id': 'message-id',
          'created_at': '2026-12-19T10:00:00Z',
          'message_source': 'transport',
        },
      );
      expect(calls.last.url.path, '/rest/v1/rpc/campus_person_thread');
      expect(jsonDecode(calls.last.body)['p_before_source'], 'transport');
    },
  );

  test(
    'Invite search uses server-confirmed mutual follows, not Following',
    () async {
      final client = await clientFor(
        (r) async => http.Response(
          jsonEncode({
            'following': [
              {'id': 'one-way', 'name': 'Aina'},
            ],
            'mutuals': [
              {'id': 'mutual', 'name': 'Akif'},
            ],
          }),
          200,
          request: r,
          headers: {'content-type': 'application/json'},
        ),
      );
      addTearDown(client.dispose);
      final service = CampusService(client: client);
      expect((await service.mutualPeople()).single['id'], 'mutual');
      expect(await service.mutualPeople('Aina'), isEmpty);
    },
  );
}
