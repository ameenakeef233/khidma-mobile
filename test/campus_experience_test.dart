import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:fyptest/models/shared_resource.dart';
import 'package:fyptest/services/campus_service.dart';
import 'package:fyptest/widgets/campus_ui.dart';
import 'package:fyptest/widgets/campus_sharing.dart';
import 'package:fyptest/pages/explore_page.dart';
import 'package:fyptest/widgets/campus_conversations.dart';
import 'package:fyptest/widgets/khidma_theme.dart';

import 'carpool_service_test.dart' show clientFor;

const id = '00000000-0000-0000-0000-000000000001';

void main() {
  test('inbox previews only pair authorized inbox conversations with recent rows', () {
    final rows = withRecentMessages(
      [
        {'circle_id': 'circle-a', 'peer_id': null, 'title': 'Studio friends', 'unread': 2},
        {'circle_id': null, 'peer_id': 'person-a', 'title': 'Aisha', 'unread': 0},
      ],
      [
        {'circle_id': 'circle-a', 'sender_id': 'person-a', 'body': 'Meet at 4', 'created_at': '2026-12-08T08:00:00Z'},
        {'circle_id': null, 'sender_id': 'person-a', 'recipient_id': 'me', 'body': '', 'content_kind': 'private', 'created_at': '2026-12-08T07:00:00Z'},
        {'circle_id': 'another-circle', 'sender_id': 'person-b', 'body': 'Hidden', 'created_at': '2026-12-08T09:00:00Z'},
      ],
      'me',
    );
    expect(rows.length, 2);
    expect(rows.first['preview'], 'Meet at 4');
    expect(rows.last['preview'], 'Private share');
    expect(rows.toString(), isNot(contains('Hidden')));
  });

  testWidgets('sharing requires a selected recipient and private sharing excludes Circles', (tester) async {
    final sends = <(String, bool)>[];
    await tester.pumpWidget(MaterialApp(
      theme: KhidmaTheme.light(),
      home: Scaffold(body: RecipientPicker(
        isPrivate: true,
        header: const Text('Private booking status'),
        people: const [{'id': 'person-a', 'name': 'Aisha'}],
        circles: const [{'id': 'circle-a', 'name': 'Studio friends'}],
        busy: false,
        onSend: (id, circle) => sends.add((id, circle)),
      )),
    ));
    expect(find.text('Studio friends'), findsNothing);
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
    await tester.tap(find.text('Aisha'));
    await tester.pump();
    expect(sends, isEmpty);
    await tester.tap(find.text('Share with Aisha'));
    expect(sends, [('person-a', false)]);
  });
  test('structured internal references round-trip supported content', () {
    for (final kind in SharedResource.kinds) {
      final reference = SharedResource(kind, id);
      final parsed = SharedResource.fromMap(reference.toMap())!;
      expect(parsed.kind, kind);
      expect(parsed.id, id);
    }
  });
  test(
    'internal references reject URLs and unsupported private record types',
    () {
      for (final data in [
        <String, dynamic>{'kind': 'booking', 'id': id},
        {'kind': 'carpool', 'id': 'https://example.invalid/$id'},
        {'kind': 'listing', 'id': 'invalid'},
        {'kind': null, 'id': id},
      ]) {
        expect(SharedResource.fromMap(data), isNull);
      }
    },
  );
  test('request IDs are UUID v4 and distinct for independent operations', () {
    final ids = List.generate(100, (_) => campusRequestId());
    expect(ids.toSet().length, 100);
    expect(
      ids.every(
        (value) => RegExp(
          r'^[a-f0-9-]{14}4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$',
        ).hasMatch(value),
      ),
      true,
    );
  });
  test(
    'private preview uses authenticated RPC without querying booking tables',
    () async {
      final requests = <http.Request>[];
      final client = await clientFor((request) async {
        requests.add(request);
        return http.Response(
          '{"title":"Shared trip status","status":"accepted"}',
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      });
      addTearDown(client.dispose);
      final result = await CampusService(client: client)
          .preview(const SharedResource('private', id));
      expect(result!['status'], 'accepted');
      expect(requests.single.url.path, '/rest/v1/rpc/campus_preview');
      expect(jsonDecode(requests.single.body), {
        'p_kind': 'private',
        'p_id': id,
      });
    },
  );
  test('message pagination uses a stable composite cursor and authorized thread RPC', () async {
    late http.Request request;
    final client = await clientFor((r) async {
      request = r;
      return http.Response(
        '[]',
        200,
        request: r,
        headers: {'content-type': 'application/json'},
      );
    });
    addTearDown(client.dispose);
    await CampusService(client: client).messages(
      circleId: id,
      before: {'id': id, 'created_at': '2026-12-07T00:00:00Z'},
    );
    final params = jsonDecode(request.body);
    expect(request.url.path, '/rest/v1/rpc/campus_thread');
    expect(params['p_before_id'], id);
    expect(params['p_circle'], id);
  });
  test(
    'feeds coalesce events, serialize reads and stop after cancellation',
    () async {
      final client = await clientFor((r) async => http.Response('{}', 200));
      addTearDown(client.dispose);
      final events = StreamController<void>.broadcast();
      addTearDown(events.close);
      final first = Completer<int>(), second = Completer<int>();
      int calls = 0;
      final values = <int>[];
      final sub = CampusService(client: client, invalidations: events.stream)
          .watch(() {
            calls++;
            return calls == 1 ? first.future : second.future;
          })
          .listen(values.add);
      events.add(null);
      events.add(null);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(calls, 1);
      first.complete(1);
      await Future<void>.delayed(Duration.zero);
      expect(calls, 2);
      second.complete(2);
      await Future<void>.delayed(Duration.zero);
      expect(values, [1, 2]);
      await sub.cancel();
      events.add(null);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(calls, 2);
    },
  );
  test('logout discards an in-flight previous-account response', () async {
    final client = await clientFor((r) async => http.Response('{}', 200));
    addTearDown(client.dispose);
    final events = StreamController<void>.broadcast();
    addTearDown(events.close);
    final request = Completer<String>();
    final values = <String>[];
    final errors = <Object>[];
    final sub = CampusService(
      client: client,
      invalidations: events.stream,
    ).watch(() => request.future).listen(values.add, onError: errors.add);
    await client.auth.signOut();
    request.complete('previous account data');
    await Future<void>.delayed(Duration.zero);
    events.add(null);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(values, isEmpty);
    expect(errors, isNotEmpty);
    await sub.cancel();
  });
  testWidgets(
    'unavailable preview is terminal UI rather than an endless spinner',
    (tester) async {
      final client = (await tester.runAsync(
        () => clientFor((r) async => http.Response('{}', 200, request: r)),
      ))!;
      addTearDown(client.dispose);
      final events = StreamController<void>.broadcast();
      addTearDown(events.close);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CampusFeed<Map<String, dynamic>?>(
              service: CampusService(
                client: client,
                invalidations: events.stream,
              ),
              load: () async => null,
              builder: (_, value) =>
                  Text(value == null ? 'Unavailable' : 'Available'),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Unavailable'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets('feed access failure removes prior content and exposes Retry', (
    tester,
  ) async {
    final client = (await tester.runAsync(
      () => clientFor((r) async => http.Response('{}', 200, request: r)),
    ))!;
    addTearDown(client.dispose);
    final events = StreamController<void>.broadcast();
    addTearDown(events.close);
    bool permitted = true;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CampusFeed<String>(
            service: CampusService(
              client: client,
              invalidations: events.stream,
            ),
            load: () async {
              if (!permitted) throw StateError('Removed');
              return 'Private Circle content';
            },
            builder: (_, value) => Text(value),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Private Circle content'), findsOneWidget);
    permitted = false;
    events.add(null);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();
    expect(find.text('Private Circle content'), findsNothing);
    expect(find.text('Retry'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
    'hidden feed pauses subscriptions without treating null as data',
    (tester) async {
      final client = (await tester.runAsync(
        () => clientFor((r) async => http.Response('{}', 200, request: r)),
      ))!;
      addTearDown(client.dispose);
      final events = StreamController<void>.broadcast();
      addTearDown(events.close);
      int calls = 0;
      Widget app(bool active) => MaterialApp(
        home: TickerMode(
          enabled: active,
          child: CampusFeed<int>(
            service: CampusService(
              client: client,
              invalidations: events.stream,
            ),
            load: () async => ++calls,
            builder: (_, value) => Text('$value'),
          ),
        ),
      );
      await tester.pumpWidget(app(false));
      expect(calls, 0);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(app(true));
      await tester.pump();
      expect(calls, 1);
      await tester.pumpWidget(app(false));
      events.add(null);
      await tester.pump(const Duration(milliseconds: 100));
      expect(calls, 1);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'shared content fits narrow screens and large text without truncation',
    (tester) async {
      tester.view.physicalSize = const Size(320, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.8)),
            child: child!,
          ),
          home: const Scaffold(
            body: SingleChildScrollView(
              child: SharedContentCard(
                resource: SharedResource('listing', id),
                resolved: true,
                preview: {
                  'title': 'A long campus Marketplace item title with important details',
                  'detail': 'RM 12345678.90',
                  'status': 'unavailable',
                },
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.textContaining('12345678.90'), findsOneWidget);
    },
  );
  testWidgets(
    'Explore retains direct service access without opening eager maps',
    (tester) async {
      await tester.pumpWidget(const MaterialApp(home: ExplorePage()));
      for (final label in [
        'Private ride',
        'Carpool',
        'Delivery',
        'Marketplace',
        'Campus Live Radar',
      ]) {
        expect(find.text(label), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('recoverable form failure preserves typed input', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => campusForm(context, 'Circle', {
                'Name': '',
              }, (_) async => throw StateError('Offline')),
              child: const Text('Create'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Retained Circle name');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Retained Circle name'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
