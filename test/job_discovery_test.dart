import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fyptest/services/booking_service.dart';
import 'package:fyptest/services/campus_service.dart';
import 'package:fyptest/services/delivery_service.dart';
import 'package:fyptest/services/notification_service.dart';
import 'package:fyptest/models/notification.dart';
import 'package:fyptest/widgets/app_banner_host.dart';
import 'package:fyptest/widgets/driver_job_hint.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'carpool_service_test.dart' show driverClientFor;
import 'work_navigation_test.dart'
    show SoloFixture, DeliveryFixture, StatusFixture;

class NoNotifications extends NotificationService {
  NoNotifications(SupabaseClient client) : super(client: client);
  @override
  Stream<List<AppNotification>> watchNotifications() => Stream.value([]);
}

void main() {
  for (final table in ['transport_bookings', 'delivery_requests']) {
    test(
      '$table discovery reloads initial jobs and jobs released after payment',
      () async {
        var version = 0;
        final events = StreamController<void>.broadcast();
        final client = await driverClientFor((request) async {
          expect(request.method, 'GET');
          expect(request.url.queryParameters['status'], 'eq.finding_driver');
          expect(request.url.queryParameters['driver_id'], 'is.null');
          expect(request.url.queryParameters['rider_id'], 'neq.qa-rider');
          return http.Response(
            jsonEncode([
              {
                'id': 'job-$version',
                'rider_id': 'customer',
                'status': 'finding_driver',
                'scheduled_at': '2026-12-13T12:00:00Z',
                'created_at': '2026-12-13T12:00:00Z',
              },
            ]),
            200,
            request: request,
            headers: {'content-type': 'application/json'},
          );
        });
        addTearDown(client.dispose);
        final updates = CampusService(
          client: client,
          invalidations: events.stream,
        );
        final stream = table == 'transport_bookings'
            ? BookingService(client: client, updates: updates)
                  .watchAvailableBookings()
                  .map((rows) => rows.map((r) => r.id).toList())
            : DeliveryService(client: client, updates: updates)
                  .watchAvailableRequests()
                  .map((rows) => rows.map((r) => r.id).toList());
        final results = <List<String>>[];
        final first = Completer<void>(), second = Completer<void>();
        final sub = stream.listen((rows) {
          results.add(rows);
          if (results.length == 1) first.complete();
          if (results.length == 2) second.complete();
        });
        await first.future;
        version++;
        events.add(null);
        await second.future;
        expect(results, [
          ['job-0'],
          ['job-1'],
        ]);
        await sub.cancel();
        await events.close();
      },
    );
  }

  testWidgets('Normal mode shows a compact live hint without job acceptance', (
    tester,
  ) async {
    final available = StreamController<int>();
    addTearDown(available.close);
    var opened = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DriverJobHint(
            counts: [
              available.stream,
              Stream.value(1),
              Stream.value(2),
              Stream.value(0),
              Stream.value(0),
            ],
            onOpenJobs: () => opened = true,
          ),
        ),
      ),
    );
    available.add(2);
    await tester.pumpAndSettle();
    expect(find.text('New job requests'), findsOneWidget);
    expect(
      find.text('2 private ride requests · 1 delivery request'),
      findsOneWidget,
    );
    expect(find.text('Your ongoing jobs: 2 private rides'), findsOneWidget);
    expect(
      find.text('Tap to switch to Job mode and view jobs.'),
      findsOneWidget,
    );
    expect(find.text('Accept'), findsNothing);
    expect(tester.getSize(find.byType(ListTile)).height, lessThan(200));
    available.add(0);
    await tester.pumpAndSettle();
    expect(find.text('1 delivery request'), findsOneWidget);
    expect(find.textContaining('0 active'), findsNothing);
    await tester.tap(find.byType(ListTile));
    expect(opened, true);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final startOnline in [false, true]) {
    testWidgets(
      'existing offers appear when ${startOnline ? 'opening Job mode online' : 'going online after opening Job mode'}',
      (tester) async {
        final client = (await tester.runAsync(
          () => driverClientFor(
            (r) async => http.Response('[]', 200, request: r),
          ),
        ))!;
        addTearDown(client.dispose);
        final status = StatusFixture(client)..online = startOnline;
        await tester.pumpWidget(
          MaterialApp(
            home: AppBannerHost(
              isDriver: true,
              bookingService: SoloFixture(client),
              deliveryService: DeliveryFixture(client),
              statusService: status,
              notificationService: NoNotifications(client),
              child: const Scaffold(body: Text('Jobs')),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        if (!startOnline) {
          expect(find.text('ACCEPT'), findsNothing);
          status.online = true;
          await tester.pump(const Duration(seconds: 5));
          await tester.pump(const Duration(milliseconds: 350));
        }
        expect(find.text('ACCEPT'), findsOneWidget);
        expect(find.text('Open solo'), findsOneWidget);
        expect(find.text('Own booking'), findsNothing);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}
