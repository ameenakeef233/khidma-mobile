import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:fyptest/models/notification.dart';
import 'package:fyptest/pages/notifications_page.dart';
import 'package:fyptest/services/notification_service.dart';
import 'package:fyptest/services/campus_service.dart';
import 'package:fyptest/widgets/attention_badge.dart';
import 'package:fyptest/widgets/notifications_button.dart';
import 'package:fyptest/widgets/khidma_theme.dart';

import 'carpool_service_test.dart' show clientFor;

AppNotification notice(
  String id, {
  DateTime? at,
  bool read = false,
  String type = 'driver_changed',
}) => AppNotification(
  id: id,
  type: type,
  title: 'Driver telah ditukar',
  body: 'Driver baharu anda telah dipilih.',
  referenceType: 'transport_booking',
  referenceId: 'ride',
  isRead: read,
  createdAt: at ?? DateTime.now(),
);

class NotificationFixture implements NotificationService {
  List<AppNotification> items;
  NotificationFixture(this.items);
  final events = StreamController<void>.broadcast();
  final readCalls = <List<String>>[], deleted = <String>[];
  bool fail = false;
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
  @override
  Stream<List<AppNotification>> watchNotifications() async* {
    yield items;
    yield* events.stream.map((_) => items);
  }

  @override
  Stream<int> watchUnreadCount({bool includeMessages = true}) async* {
    expect(includeMessages, isFalse);
    int count() => items.where((n) => !n.isRead).length;
    yield count();
    yield* events.stream.map((_) => count());
  }

  @override
  Future<void> markAllAsRead() =>
      markManyAsRead(items.where((n) => !n.isRead).map((n) => n.id).toList());
  @override
  Future<void> markManyAsRead(Iterable<String> ids) async {
    readCalls.add(ids.toList());
    if (fail) throw StateError('offline');
    items = [
      for (final n in items)
        AppNotification(
          id: n.id,
          type: n.type,
          title: n.title,
          body: n.body,
          referenceType: n.referenceType,
          referenceId: n.referenceId,
          isRead: n.isRead || ids.contains(n.id),
          createdAt: n.createdAt,
        ),
    ];
    events.add(null);
  }

  @override
  Future<void> deleteNotification(String id) async {
    deleted.add(id);
    items.removeWhere((n) => n.id == id);
    events.add(null);
  }
}

class NotificationUpdates implements CampusService {
  int notified = 0;
  @override
  void notifyChanges() {
    notified++;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

void main() {
  test('admin cancellation preserves its actual follow-up reason', () {
    final update = AppNotification(
      id: 'admin-note',
      type: 'admin_service_cancelled',
      title: 'Booking cancelled',
      body: 'The pickup point is temporarily closed.',
      referenceType: 'delivery_request',
      referenceId: 'delivery',
      isRead: false,
      createdAt: DateTime(2026),
    );
    expect(update.englishTitle, 'Delivery cancelled');
    expect(update.englishBody, 'The pickup point is temporarily closed.');
  });
  test('driver approval notification identifies the actual decision', () {
    final update = AppNotification(
      id: 'approval',
      type: 'admin_driver_application_approved',
      title: 'Driver application approved',
      body: 'Open your profile to switch to Job mode.',
      referenceType: 'profile',
      referenceId: 'me',
      isRead: false,
      createdAt: DateTime(2026),
    );
    expect(update.englishTitle, 'Driver application approved');
    expect(update.englishBody, 'Open your profile to switch to Job mode.');
  });

  const capture = bool.fromEnvironment('CAPTURE_NOTIFICATIONS_UI');
  setUpAll(() async {
    if (!capture) return;
    final root = Platform.environment['KHIDMA_PREVIEW_FONT_DIR']!;
    for (final (family, file) in [
      ('Roboto', 'Roboto-Regular.ttf'),
      ('MaterialIcons', 'MaterialIcons-Regular.otf'),
    ]) {
      await (FontLoader(family)..addFont(
            File('$root/$file').readAsBytes().then(ByteData.sublistView),
          ))
          .load();
    }
  });
  test('legacy system notifications are presented entirely in English', () {
    expect(notice('a').englishTitle, 'Your driver has changed');
    expect(notice('a').englishBody, contains('Open your booking'));
    expect(
      notice('a', type: 'payment_cancelled').englishTitle,
      'Private ride payment cancelled',
    );
    expect(
      notice('a', type: 'job_handoff_cancelled').englishTitle,
      'Job handover cancelled',
    );
    final cancelled = notice('a', type: 'carpool_passenger_cancelled');
    expect(cancelled.englishTitle, 'Passenger left your carpool');
    expect(cancelled.englishTitle, isNot('Carpool cancelled'));
    expect(
      notice('a', type: 'job_handoff_offer').englishBody,
      contains('chat'),
    );
  });
  test(
    'read batches are scoped to the account, bounded and notify badges',
    () async {
      final calls = <http.Request>[];
      final client = await clientFor((r) async {
        calls.add(r);
        return http.Response(
          '[]',
          200,
          request: r,
          headers: {'content-type': 'application/json'},
        );
      });
      addTearDown(client.dispose);
      final updates = NotificationUpdates();
      final service = NotificationService(client: client, updates: updates);
      await service.markManyAsRead(List.generate(205, (i) => 'id-$i'));
      expect(calls, hasLength(3));
      expect(
        calls.every(
          (r) =>
              r.method == 'PATCH' &&
              r.url.queryParameters['user_id'] == 'eq.qa-rider' &&
              r.url.queryParameters['is_read'] == 'eq.false',
        ),
        isTrue,
      );
      expect(updates.notified, 1);
      await service.markManyAsRead([]);
      expect(calls, hasLength(3));
    },
  );
  testWidgets(
    'opening Notifications clears the bell and all loaded unread rows without tapping them',
    (tester) async {
      final service = NotificationFixture([notice('a'), notice('b')]);
      await tester.pumpWidget(
        MaterialApp(
          theme: KhidmaTheme.light(),
          home: Scaffold(
            appBar: AppBar(
              actions: [NotificationsButton(isDriver: false, service: service)],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<AttentionBadge>(find.byType(AttentionBadge)).count,
        2,
      );
      await tester.tap(find.byTooltip('Notifications'));
      await tester.pumpAndSettle();
      expect(service.readCalls.single.toSet(), {'a', 'b'});
      expect(find.byKey(const ValueKey('notification-unread')), findsNothing);
      expect(find.text('Driver telah ditukar'), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(
        tester.widget<AttentionBadge>(find.byType(AttentionBadge)).count,
        0,
      );
      await tester.pumpWidget(const SizedBox());
      await service.events.close();
    },
  );
  testWidgets(
    'failed marking keeps unread status and provides a working retry',
    (tester) async {
      final service = NotificationFixture([notice('a')])..fail = true;
      await tester.pumpWidget(
        MaterialApp(home: NotificationsPage(isDriver: false, service: service)),
      );
      await tester.pumpAndSettle();
      expect(service.items.single.isRead, isFalse);
      expect(find.text('Retry marking as read'), findsOneWidget);
      service.fail = false;
      await tester.tap(find.text('Retry marking as read'));
      await tester.pumpAndSettle();
      expect(service.items.single.isRead, isTrue);
      expect(find.byKey(const ValueKey('notification-unread')), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await service.events.close();
    },
  );
  testWidgets(
    'notifications arriving behind another page remain unread until returning',
    (tester) async {
      final service = NotificationFixture([notice('a')]);
      await tester.pumpWidget(
        MaterialApp(
          home: NotificationsPage(
            isDriver: false,
            service: service,
            onOpen: (context, n) async {
              await Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => Scaffold(
                    appBar: AppBar(title: const Text('Booking')),
                    body: const Text('Booking details'),
                  ),
                ),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Your driver has changed'));
      await tester.pumpAndSettle();
      service.items = [...service.items, notice('new')];
      service.events.add(null);
      await tester.pumpAndSettle();
      expect(service.items.last.isRead, isFalse);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(service.items.last.isRead, isTrue);
      expect(service.readCalls.last, ['new']);
      await tester.pumpWidget(const SizedBox());
      await service.events.close();
    },
  );
  for (final large in [false, true]) {
    testWidgets(
      'notification groups, delete and English content fit the phone: large=$large',
      (tester) async {
        tester.view.physicalSize = Size(large ? 320 : 390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final service = NotificationFixture([
          notice('a'),
          notice(
            'b',
            at: DateTime.now().subtract(const Duration(days: 1)),
            type: 'carpool_passenger_cancelled',
          ),
        ]);
        final key = GlobalKey();
        var theme = large ? KhidmaTheme.dark() : KhidmaTheme.light();
        if (capture)
          theme = theme.copyWith(
            textTheme: theme.textTheme.apply(fontFamily: 'Roboto'),
            appBarTheme: theme.appBarTheme.copyWith(
              titleTextStyle: theme.appBarTheme.titleTextStyle?.copyWith(
                fontFamily: 'Roboto',
              ),
            ),
          );
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(large ? 2 : 1)),
              child: RepaintBoundary(key: key, child: child!),
            ),
            home: NotificationsPage(isDriver: false, service: service),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Today'), findsOneWidget);
        if (!large) expect(find.text('Yesterday'), findsOneWidget);
        expect(tester.takeException(), isNull);
        if (capture) {
          final boundary =
              key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          await tester.runAsync(() async {
            final image = await boundary.toImage(pixelRatio: 2);
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            await File(
              '${Platform.environment['KHIDMA_PREVIEW_DIR']!}/notifications-${large ? 'large' : 'normal'}.png',
            ).writeAsBytes(bytes!.buffer.asUint8List());
            image.dispose();
          });
        }
        await tester.drag(
          find.text('Your driver has changed').hitTestable(),
          const Offset(-500, 0),
        );
        await tester.pumpAndSettle();
        expect(service.deleted, ['a']);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        await service.events.close();
      },
    );
  }
}
