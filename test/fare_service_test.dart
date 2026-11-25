import 'package:flutter_test/flutter_test.dart';
import 'package:fyptest/services/fare_service.dart';
import 'package:fyptest/services/delivery_fare_service.dart';

void main() {
  test('solo minimum, distance pricing and cent rounding', () {
    expect(FareService.estimate(0), 5);
    expect(FareService.estimate(1), 5);
    expect(FareService.estimate(10), 15);
    expect(FareService.estimate(13.2916667), 18.95);
  });
  test('carpool divides the existing total, including seat fallback', () {
    expect(FareService.carpoolTotal(10), 15);
    expect(FareService.carpoolPerSeat(10, 3), 5);
    expect(FareService.carpoolPerSeat(10, 0), 15);
    expect(FareService.carpoolPerSeat(10, 4), 3.75);
  });
  test('delivery minimum and rounding preserve published rates', () {
    expect(DeliveryFareService.deliveryFee(0), 3);
    expect(DeliveryFareService.deliveryFee(2), 3);
    expect(DeliveryFareService.deliveryFee(10), 7);
    expect(DeliveryFareService.deliveryFee(3.333), 3.67);
  });
  test('shopping assistance is separate from transport and item budget', () {
    expect(DeliveryFareService.serviceFee(10, 'food'), 9);
    expect(DeliveryFareService.serviceFee(10, 'essentials'), 9);
    expect(DeliveryFareService.serviceFee(10, 'parcel'), 7);
    expect(DeliveryFareService.assistanceFee('parcel'), 0);
  });
}
