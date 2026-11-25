import 'package:flutter_test/flutter_test.dart';
import 'package:fyptest/models/carpool_ride.dart';
void main() {
  test('ride retains destination coordinates for edit and active route', () {
    final ride = CarpoolRide.fromMap({'id':'ride','driver_id':'driver','departure_at':'2026-12-01T00:00:00Z','created_at':'2026-11-25T00:00:00Z','destination_lat':2.3,'destination_lng':102.4});
    // Dynamic access allows a failing reproduction before the model gains these fields.
    expect((ride as dynamic).destinationLat, 2.3);
    expect((ride as dynamic).destinationLng, 102.4);
  });
}
