import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:fyptest/models/carpool_booking.dart';
import 'package:fyptest/models/delivery_request.dart';
import 'package:fyptest/widgets/delivery_flow_panel.dart';
import 'package:fyptest/models/carpool_ride.dart';
import 'package:fyptest/pages/booking_detail_page.dart';
import 'package:fyptest/pages/carpool_ride_detail_page.dart';
import 'package:fyptest/pages/delivery_detail_page.dart';
import 'package:fyptest/pages/marketplace_order_detail_page.dart';
import 'package:fyptest/services/campus_service.dart';
import 'package:fyptest/services/booking_service.dart';
import 'package:fyptest/services/delivery_service.dart';
import 'package:fyptest/services/carpool_service.dart';
import 'package:fyptest/widgets/activity_details.dart';
import 'package:fyptest/widgets/activity_location_card.dart';
import 'package:fyptest/widgets/khidma_theme.dart';

final _trip = <String, dynamic>{
  'id': 'order1234',
  'rider_id': 'buyer',
  'driver_id': 'driver',
  'pickup_name': 'UiTM Jasin · Main gate',
  'pickup_lat': 2.223,
  'pickup_lng': 102.453,
  'destination_name': 'Merlimau Bus Station',
  'destination_lat': 2.143,
  'destination_lng': 102.429,
  'distance_km': 9.2,
  'fare': 8.5,
  'status': 'completed',
  'payment_status': 'paid',
  'payment_method': 'cash',
  'scheduled_at': '2026-12-20T14:30:00Z',
  'created_at': '2026-12-20T14:30:00Z',
  'category': 'food',
  'instructions': 'Leave at the guardhouse.',
  'food_items': ['Chicken rice'],
  'item_budget': 12,
  'item_cost': 10,
};
final _listing = <String, dynamic>{
  'id': 'item',
  'seller_id': 'seller',
  'name': 'Casio scientific calculator',
  'price': 40,
  'condition': 'like_new',
  'deal_method': 'delivery',
  'fulfillment_method': 'seller',
  'created_at': '2026-12-20T14:30:00Z',
  'pickup_name': 'UiTM Jasin · Main gate',
  'pickup_lat': 2.223,
  'pickup_lng': 102.453,
};

class _Updates extends CampusService {
  _Updates() : super(invalidations: const Stream.empty());
  @override
  String get userId => 'buyer';
}

class _Carpool extends CarpoolService {
  final rideChanges = StreamController<CarpoolRide?>.broadcast();
  final bookingChanges = StreamController<CarpoolBooking?>.broadcast();
  @override
  Stream<CarpoolRide?> watchRide(String id) async* {
    yield CarpoolRide.fromMap({
      ..._trip,
      'departure_at': '2026-12-20T14:30:00Z',
      'total_seats': 3,
      'seats_remaining': 1,
      'price_per_seat': 6,
    });
    yield* rideChanges.stream;
  }

  @override
  Stream<CarpoolBooking?> watchMyBookingForRide(String id) async* {
    yield CarpoolBooking.fromMap({
      'id': 'booking',
      'ride_id': 'order1234',
      'rider_id': 'buyer',
      'status': 'completed',
      'payment_status': 'paid',
      'seats_requested': 1,
      'created_at': '2026-12-20T14:30:00Z',
    });
    yield* bookingChanges.stream;
  }

  Future<void> close() async {
    await rideChanges.close();
    await bookingChanges.close();
  }
}

void main() {
  setUpAll(() async {
    if (const bool.fromEnvironment('CAPTURE_DETAIL_UI')) {
      final root = Platform.environment['KHIDMA_PREVIEW_FONT_DIR']!;
      for (final font in ['Roboto', 'MaterialIcons']) {
        final filename = font == 'Roboto'
            ? 'Roboto-Regular.ttf'
            : 'MaterialIcons-Regular.otf';
        final loader = FontLoader(font)
          ..addFont(
            File('$root/$filename')
                .readAsBytes()
                .then((b) => ByteData.sublistView(b)),
          );
        await loader.load();
      }
    }
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/shared_preferences'),
          (call) async => call.method == 'getAll' ? <String, Object>{} : true,
        );
    await Supabase.initialize(
      url: 'https://qa.invalid',
      publishableKey: 'test-key',
      authOptions: const FlutterAuthClientOptions(
        autoRefreshToken: false,
        detectSessionInUri: false,
        localStorage: EmptyLocalStorage(),
      ),
      httpClient: MockClient((request) async {
        final table = request.url.pathSegments.last;
        final row = switch (table) {
          'transport_bookings' || 'delivery_requests' => _trip,
          'marketplace_listings' => _listing,
          'marketplace_orders' => <String, dynamic>{
            'id': 'order1234',
            'listing_id': 'item',
            'buyer_id': 'buyer',
            'seller_id': 'seller',
            'amount': 40,
            'status': 'completed',
            'payment_status': 'paid',
            'deal_method': 'delivery',
            'fulfillment_method': 'seller',
            'created_at': '2026-12-20T14:30:00Z',
          },
          'profiles' => <String, dynamic>{'id': 'driver', 'name': 'Akif'},
          _ => <String, dynamic>{},
        };
        final single = request.headers.entries.any(
          (h) => h.key.toLowerCase() == 'accept' && h.value.contains('object'),
        );
        return http.Response(
          jsonEncode(
            single
                ? row
                : row.isEmpty
                ? []
                : [row],
          ),
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
  });
  tearDownAll(() => Supabase.instance.dispose());

  for (final name in ['Private ride', 'Carpool', 'Delivery', 'Marketplace']) {
    for (final large in [false, true]) {
      testWidgets(
        '$name uses the shared detail layout at ${large ? 'large text/dark' : 'normal text/light'}',
        (tester) async {
          final carpool = _Carpool();
          final key = GlobalKey();
          tester.view.physicalSize = Size(large ? 320 : 390, 844);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final page = switch (name) {
            'Private ride' => BookingDetailPage(
              bookingId: 'order1234',
              isDriver: false,
              service: BookingService(updates: _Updates()),
            ),
            'Carpool' => CarpoolRideDetailPage(
              rideId: 'order1234',
              carpoolService: carpool,
            ),
            'Delivery' => DeliveryDetailPage(
              requestId: 'order1234',
              service: DeliveryService(updates: _Updates()),
            ),
            _ => MarketplaceOrderDetailPage(
              orderId: 'order1234',
              updates: _Updates(),
            ),
          };
          await tester.pumpWidget(
            MaterialApp(
              theme: (large ? KhidmaTheme.dark() : KhidmaTheme.light())
                  .copyWith(
                    appBarTheme:
                        (large ? KhidmaTheme.dark() : KhidmaTheme.light())
                            .appBarTheme
                            .copyWith(
                              titleTextStyle:
                                  (large
                                          ? KhidmaTheme.dark()
                                          : KhidmaTheme.light())
                                      .appBarTheme
                                      .titleTextStyle
                                      ?.copyWith(fontFamily: 'Roboto'),
                            ),
                  ),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(large ? 2 : 1)),
                child: RepaintBoundary(key: key, child: child!),
              ),
              home: page,
            ),
          );
          await tester.pumpAndSettle();
          expect(
            find.byType(ActivityDetailBody),
            findsOneWidget,
            reason: tester
                .widgetList<Text>(find.byType(Text))
                .map((t) => t.data)
                .join(' | '),
          );
          final body = tester.widget<ActivityDetailBody>(
            find.byType(ActivityDetailBody),
          );
          expect(body.children.first, isA<ActivitySummaryCard>());
          expect(body.children.whereType<ActivityLocationCard>(), hasLength(1));
          final headings = body.children
              .whereType<ActivitySection>()
              .map((s) => s.title)
              .toList();
          if (name != 'Marketplace') {
            expect(headings, isEmpty);
          }
          if (name == 'Carpool') {
            expect(body.children.whereType<ActivityPaymentCard>(), isEmpty);
            expect(
              find.byKey(const ValueKey('carpool-driver')),
              findsOneWidget,
            );
            expect(
              find.byTooltip('Share ride'),
              CampusService.enabled ? findsOneWidget : findsNothing,
            );
          } else {
            if (name == 'Marketplace') {
              expect(headings.take(2), ['Details', 'People']);
            } else {
              expect(
                body.children.whereType<ActivityPersonHeader>(),
                hasLength(1),
              );
              expect(
                body.children.whereType<ActivityPersonHeader>().single.userId,
                'driver',
              );
              if (CampusService.enabled) {
                expect(
                  tester.widget<AppBar>(find.byType(AppBar)).actions,
                  hasLength(1),
                );
                expect(find.byIcon(Icons.ios_share_rounded), findsOneWidget);
              }
              expect(
                tester.getBottomLeft(find.byType(ActivityPersonHeader)).dy,
                lessThan(tester.getTopLeft(find.byType(GoogleMap)).dy),
              );
            }
            final payment = body.children
                .whereType<ActivityPaymentCard>()
                .single;
            expect(payment.flat, name != 'Marketplace');
          }
          final map = tester.widget<GoogleMap>(find.byType(GoogleMap));
          expect(map.markers, hasLength(name == 'Marketplace' ? 1 : 2));
          expect(map.scrollGesturesEnabled, isFalse);
          expect(tester.getSize(find.byType(GoogleMap)).height, 200);
          expect(find.byType(DraggableScrollableSheet), findsNothing);
          expect(tester.takeException(), isNull);
          if (!large && const bool.fromEnvironment('CAPTURE_DETAIL_UI')) {
            final boundary =
                key.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary;
            await tester.runAsync(() async {
              final image = await boundary.toImage(pixelRatio: 2);
              final bytes = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              await File(
                '${Platform.environment['KHIDMA_PREVIEW_DIR']!}/${name.replaceAll(' ', '-')}.png',
              ).writeAsBytes(bytes!.buffer.asUint8List());
              image.dispose();
            });
          }
          final scroll = find.byKey(const PageStorageKey('activity-detail'));
          for (var i = 0; i < 7; i++) {
            await tester.drag(scroll, const Offset(0, -450));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
          }
          if (!large && const bool.fromEnvironment('CAPTURE_DETAIL_UI')) {
            final boundary =
                key.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary;
            await tester.runAsync(() async {
              final image = await boundary.toImage(pixelRatio: 2);
              final bytes = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              await File(
                '${Platform.environment['KHIDMA_PREVIEW_DIR']!}/${name.replaceAll(' ', '-')}-actions.png',
              ).writeAsBytes(bytes!.buffer.asUint8List());
              image.dispose();
            });
          }
          if (name == 'Carpool') {
            final scrollable = find
                .descendant(of: scroll, matching: find.byType(Scrollable))
                .first;
            tester.state<ScrollableState>(scrollable).position.jumpTo(0);
            await tester.pumpAndSettle();
            await tester.scrollUntilVisible(
              find.byKey(const ValueKey('carpool-fare')),
              200,
              scrollable: scrollable,
            );
            expect(
              tester
                  .widget<Text>(find.byKey(const ValueKey('carpool-fare')))
                  .data,
              'RM 6.00',
            );
          } else {
            final payment = body.children
                .whereType<ActivityPaymentCard>()
                .single;
            expect(
              payment.amount,
              name == 'Delivery'
                  ? 18.5
                  : name == 'Marketplace'
                  ? 40
                  : 8.5,
            );
            if (name == 'Delivery') {
              expect(
                payment.breakdown,
                contains((label: 'Delivery charge', value: 'RM 8.50')),
              );
              expect(
                payment.breakdown.where((r) => r.label == 'Delivery fee'),
                isEmpty,
              );
            }
          }
          await tester.pumpWidget(const SizedBox());
          await tester.pump();
          await carpool.close();
        },
      );
    }
  }
  for (final state in [
    'accepted',
    'awaiting_approval',
    'purchased',
    'in_progress',
  ]) {
    for (final driver in [false, true]) {
      testWidgets(
        'delivery $state ${driver ? 'runner' : 'customer'} actions fit large text',
        (tester) async {
          tester.view.physicalSize = const Size(320, 844);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          await tester.pumpWidget(
            MaterialApp(
              theme: KhidmaTheme.dark(),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: const TextScaler.linear(2)),
                child: child!,
              ),
              home: Scaffold(
                body: ActivityDetailBody(
                  children: [
                    ActivitySection(
                      title: 'Actions',
                      child: DeliveryFlowPanel(
                        request: DeliveryRequest.fromMap({
                          ..._trip,
                          'status': state,
                        }),
                        isDriver: driver,
                        embedded: true,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text('Total to pay'), findsNothing);
          expect(tester.takeException(), isNull);
          await tester.drag(find.byType(ListView), const Offset(0, -600));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
  testWidgets('missing marketplace coordinates stay readable at large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: Scaffold(
            body: ActivityDetailBody(
              children: const [
                ActivityLocationCard(
                  pickupName: 'Campus library',
                  unavailableMessage:
                      'No item location was recorded. Ask the seller in chat.',
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(GoogleMap), findsNothing);
  });
  testWidgets('map expands with gestures and preserves the two locations', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ActivityLocationCard(
            pickup: activityLocation('Campus', 2.2, 102.4),
            destination: activityLocation('Station', 2.1, 102.5),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Expand map'));
    await tester.pumpAndSettle();
    final map = tester.widget<GoogleMap>(find.byType(GoogleMap).last);
    expect(map.markers, hasLength(2));
    expect(map.scrollGesturesEnabled, isTrue);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(
      tester.widget<GoogleMap>(find.byType(GoogleMap)).scrollGesturesEnabled,
      isFalse,
    );
  });
  testWidgets(
    'missing coordinates keep named addresses without a fabricated map',
    (tester) async {
      expect(activityLocation('Unknown', 0, 0), isNull);
      expect(activityLocation('Invalid', 99, 102), isNull);
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: ActivityLocationCard(
              pickupName: 'Campus library',
              destinationName: 'Student residence',
            ),
          ),
        ),
      );
      expect(find.byType(GoogleMap), findsNothing);
      expect(find.text('Campus library'), findsOneWidget);
      expect(find.text('Student residence'), findsOneWidget);
      expect(
        find.text('No location was recorded for this activity.'),
        findsOneWidget,
      );
    },
  );
}
