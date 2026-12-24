import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:fyptest/models/carpool_ride.dart';
import 'package:fyptest/services/available_carpool_rides.dart';

CarpoolRide ride(
  String id,
  String departure, {
  String status = 'open',
  int seats = 1,
}) => CarpoolRide.fromMap({
  'id': id,
  'driver_id': 'driver',
  'departure_at': departure,
  'created_at': '2026-11-24T00:00:00Z',
  'status': status,
  'seats_remaining': seats,
  'total_seats': 3,
  'price_per_seat': 5,
});

void main() {
  testWidgets('past and exact departure excluded; future offset times remain', (
    tester,
  ) async {
    final source = StreamController<List<CarpoolRide>>();
    final results = <List<CarpoolRide>>[];
    final sub = availableCarpoolRides(
      source.stream,
      clock: () => DateTime.utc(2026, 11, 24, 10),
    ).listen(results.add);
    source.add([
      ride('past', '2026-11-24T09:59:59Z'),
      ride('now', '2026-11-24T18:00:00+08:00'),
      ride('future', '2026-11-24T18:05:01+08:00'),
      ride('full', '2026-11-25T10:00:00Z', status: 'full'),
      ride('cancelled', '2026-11-25T10:00:00Z', status: 'cancelled'),
      ride('completed', '2026-11-25T10:00:00Z', status: 'completed'),
      ride('empty', '2026-11-25T10:00:00Z', seats: 0),
    ]);
    await tester.pump();
    expect(results.single.map((r) => r.id), ['future']);
    unawaited(sub.cancel());
    await tester.pump();
    unawaited(source.close());
    await tester.pump();
  });

  testWidgets('ride expires without a realtime database event', (tester) async {
    var now = DateTime.utc(2026, 11, 24, 10);
    final source = StreamController<List<CarpoolRide>>();
    final results = <List<CarpoolRide>>[];
    final sub = availableCarpoolRides(
      source.stream,
      clock: () => now,
    ).listen(results.add);
    source.add([
      ride('soon', '2026-11-24T10:05:01Z'),
      ride('later', '2026-11-24T10:05:05Z'),
    ]);
    await tester.pump();
    expect(results.last, hasLength(2));
    now = now.add(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(results.last.map((r) => r.id), ['later']);
    now = now.add(const Duration(seconds: 4));
    await tester.pump(const Duration(seconds: 4));
    expect(results.last, isEmpty);
    unawaited(sub.cancel());
    await tester.pump();
    unawaited(source.close());
    await tester.pump();
  });

  testWidgets(
    'seat/status updates, recovery and cancellation clean up timers',
    (tester) async {
      final source = StreamController<List<CarpoolRide>>();
      final results = <List<CarpoolRide>>[];
      final errors = <Object>[];
      final sub = availableCarpoolRides(
        source.stream,
        clock: () => DateTime.utc(2026, 11, 24, 10),
      ).listen(results.add, onError: errors.add);
      source.add([ride('ride', '2026-11-25T10:00:00Z')]);
      await tester.pump();
      expect(results.last, hasLength(1));
      source.add([
        ride('ride', '2026-11-25T10:00:00Z', status: 'full', seats: 0),
      ]);
      await tester.pump();
      expect(results.last, isEmpty);
      source.addError(StateError('network interrupted'));
      await tester.pump();
      expect(errors, hasLength(1));
      source.add([ride('ride', '2026-11-25T10:00:00Z')]);
      await tester.pump();
      expect(results.last, hasLength(1));
      unawaited(sub.cancel());
      await tester.pump();
      expect(source.hasListener, isFalse);
      unawaited(source.close());
      await tester.pump();
    },
  );
  testWidgets(
    'driver sees other eligible rides only; terminal updates disappear',
    (tester) async {
      final source = StreamController<List<CarpoolRide>>();
      final results = <List<CarpoolRide>>[];
      final sub = availableCarpoolRides(
        source.stream,
        clock: () => DateTime.utc(2026, 11, 24, 10),
        excludeDriverId: 'driver',
      ).listen(results.add);
      source.add([ride('owned', '2026-11-25T10:00:00Z')]);
      await tester.pump();
      expect(results.last, isEmpty);
      final other = CarpoolRide.fromMap({
        'id': 'other',
        'driver_id': 'other-driver',
        'departure_at': '2026-11-25T10:00:00Z',
        'created_at': '2026-11-24T00:00:00Z',
        'status': 'open',
        'seats_remaining': 1,
      });
      source.add([other]);
      await tester.pump();
      expect(results.last.map((r) => r.id), ['other']);
      source.add([
        CarpoolRide.fromMap({
          'id': 'other',
          'driver_id': 'other-driver',
          'departure_at': '2026-11-25T10:00:00Z',
          'created_at': '2026-11-24T00:00:00Z',
          'status': 'completed',
          'seats_remaining': 1,
        }),
      ]);
      await tester.pump();
      expect(results.last, isEmpty);
      unawaited(sub.cancel());
      await tester.pump();
      unawaited(source.close());
      await tester.pump();
    },
  );

  test('full or ongoing owned rides remain manageable; terminal rides move to history', () {
    final now = DateTime.utc(2026, 11, 24, 10);
    expect(
      ride(
        'full',
        '2026-11-25T10:00:00Z',
        status: 'full',
        seats: 0,
      ).isManageable(now),
      isTrue,
    );
    expect(
      ride(
        'ongoing',
        '2026-11-24T09:00:00Z',
        status: 'in_progress',
      ).isManageable(now),
      isTrue,
    );
    for (final status in ['completed', 'cancelled', 'expired']) {
      expect(
        ride(status, '2026-11-25T10:00:00Z', status: status).isManageable(now),
        isFalse,
      );
    }
    // Passing the departure time does not complete a driver's active ride.
    expect(ride('past', '2026-11-24T09:00:00Z').isManageable(now), isTrue);
  });
}
