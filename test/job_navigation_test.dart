import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fyptest/models/carpool_ride.dart';
import 'package:fyptest/models/delivery_request.dart';
import 'package:fyptest/models/transport_booking.dart';
import 'package:fyptest/widgets/navigate_button.dart';
import 'package:fyptest/widgets/driver_active_job_card.dart';
import 'package:fyptest/widgets/driver_delivery_carpool_cards.dart';
import 'package:fyptest/widgets/app_overlay.dart';
// ignore: depend_on_referenced_packages
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

class Launcher extends UrlLauncherPlatform {
  @override
  Null get linkDelegate => null;
  final urls = <Uri>[];
  bool fail = false;
  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    if (fail) throw StateError('Unavailable');
    urls.add(Uri.parse(url));
    expect(options.mode, PreferredLaunchMode.externalApplication);
    return true;
  }
}

Map<String, dynamic> data(String status) => {
  'id': 'job', 'driver_id': 'driver', 'rider_id': 'rider',
  'pickup_name': 'Campus gate', 'pickup_lat': 2.22, 'pickup_lng': 102.45,
  'destination_name': 'Library', 'destination_lat': 2.25, 'destination_lng': 102.48,
  'category': 'parcel', 'status': status, 'payment_status': 'unpaid',
  'created_at': '2026-12-01T10:00:00Z',
  'scheduled_at': '2026-12-01T10:00:00Z',
  'departure_at': '2026-12-01T10:00:00Z',
};

void main() {
  test('each service targets the current stop and hides navigation for finished jobs', () {
    for (final phase in ['assigned', 'heading_to_pickup', 'picked_up']) {
      final stop = JobNavigationTarget.transport(TransportBooking.fromMap({...data('accepted'), 'pickup_phase': phase}));
      expect(stop!.name, phase == 'picked_up' ? 'Library' : 'Campus gate');
    }
    for (final status in ['accepted', 'awaiting_approval', 'purchased', 'in_progress']) {
      final stop = JobNavigationTarget.delivery(DeliveryRequest.fromMap(data(status)));
      expect(stop!.name, ['accepted', 'awaiting_approval'].contains(status) ? 'Campus gate' : 'Library');
    }
    for (final status in ['open', 'full', 'in_progress']) {
      final stop = JobNavigationTarget.carpool(CarpoolRide.fromMap(data(status)));
      expect(stop!.name, status == 'in_progress' ? 'Library' : 'Campus gate');
    }
    for (final status in ['completed', 'cancelled', 'finding_driver', 'rejected']) {
      expect(JobNavigationTarget.transport(TransportBooking.fromMap(data(status))), isNull);
      expect(JobNavigationTarget.delivery(DeliveryRequest.fromMap(data(status))), isNull);
      expect(JobNavigationTarget.carpool(CarpoolRide.fromMap(data(status))), isNull);
    }
    for (final coordinates in [
      {'pickup_lat': 0, 'pickup_lng': 0},
      {'pickup_lat': double.nan, 'pickup_lng': 102},
      {'pickup_lat': 95, 'pickup_lng': 102},
    ]) {
      expect(JobNavigationTarget.delivery(DeliveryRequest.fromMap({...data('accepted'), ...coordinates})), isNull);
    }
  });

  for (final name in ['Google Maps', 'Waze', 'Apple Maps']) {
    testWidgets('$name launches external navigation with the order destination', (tester) async {
      final launcher = Launcher();
      final previous = UrlLauncherPlatform.instance;
      UrlLauncherPlatform.instance = launcher;
      addTearDown(() => UrlLauncherPlatform.instance = previous);
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: JobNavigateButton(
        target: JobNavigationTarget.delivery(DeliveryRequest.fromMap(data('in_progress'))),
      ))));
      await tester.tap(find.text('Navigate to destination'));
      await tester.pumpAndSettle();
      expect(find.text('Library'), findsOneWidget);
      await tester.tap(find.text(name));
      await tester.pumpAndSettle();
      expect(launcher.urls, hasLength(1));
      final uri = launcher.urls.single;
      expect(uri.queryParameters[name == 'Google Maps' ? 'destination' : name == 'Waze' ? 'll' : 'daddr'], '2.25,102.48');
    });
  }
  testWidgets('active job cards surface navigation directly', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: Column(children: [
      DriverTripJobCard(booking: TransportBooking.fromMap(data('accepted'))),
      DriverDeliveryJobCard(request: DeliveryRequest.fromMap(data('in_progress'))),
      DriverCarpoolJobCard(ride: CarpoolRide.fromMap(data('full'))),
    ])))));
    await tester.pumpAndSettle();
    expect(find.text('Navigate to pickup'), findsNWidgets(2));
    expect(find.text('Navigate to destination'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('failed launch shows a timed error instead of throwing', (tester) async {
    final previous = UrlLauncherPlatform.instance;
    UrlLauncherPlatform.instance = Launcher()..fail = true;
    addTearDown(() => UrlLauncherPlatform.instance = previous);
    await tester.pumpWidget(MaterialApp(navigatorKey: appNavigatorKey, home: Scaffold(body: JobNavigateButton(
      target: JobNavigationTarget.delivery(DeliveryRequest.fromMap(data('accepted'))),
    ))));
    await tester.tap(find.text('Navigate to pickup'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Waze'));
    await tester.pumpAndSettle();
    expect(find.text('Unable to open maps'), findsOneWidget);
    expect(find.text('OK'), findsNothing);
    await tester.pump(const Duration(seconds: 8));
    await tester.pumpAndSettle();
    expect(find.text('Unable to open maps'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
