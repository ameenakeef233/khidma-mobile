import 'dart:async';

import '../models/carpool_ride.dart';

/// Re-evaluates discovery when data changes AND when the next departure expires.
/// History streams and persisted rows are deliberately untouched.
Stream<List<CarpoolRide>> availableCarpoolRides(
  Stream<List<CarpoolRide>> source, {
  DateTime Function()? clock,
  String? excludeDriverId,
}) {
  final now = clock ?? DateTime.now;
  late StreamController<List<CarpoolRide>> controller;
  StreamSubscription<List<CarpoolRide>>? subscription;
  Timer? expiry;
  List<CarpoolRide>? latest;

  void publish() {
    expiry?.cancel();
    if (latest == null || controller.isClosed || controller.isPaused) return;
    final time = now();
    final available = latest!
        .where((ride) => ride.driverId != excludeDriverId && ride.canJoin(time))
        .toList();
    controller.add(available);
    if (available.isNotEmpty) {
      final next = available
          .map((ride) => ride.departureAt.subtract(const Duration(minutes: 5)))
          .reduce((a, b) => a.isBefore(b) ? a : b);
      expiry = Timer(next.difference(time), publish);
    }
  }

  controller = StreamController<List<CarpoolRide>>(
    onListen: () {
      subscription = source.listen(
        (rides) {
          latest = rides;
          publish();
        },
        onError: (Object error, StackTrace stack) {
          controller.addError(error, stack);
        },
        onDone: () {
          expiry?.cancel();
          controller.close();
        },
      );
    },
    onPause: () {
      expiry?.cancel();
      subscription?.pause();
    },
    onResume: () {
      subscription?.resume();
      publish();
    },
    onCancel: () async {
      expiry?.cancel();
      await subscription?.cancel();
    },
  );
  return controller.stream;
}
