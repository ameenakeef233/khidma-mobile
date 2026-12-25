abstract final class DeliveryFareService {
  static const baseDeliveryFee = 2.00;
  static const perKmRate = 0.50;
  static const minimumDeliveryFee = 3.00;
  static const outsideMinimumDeliveryFee = 5.00;

  static double deliveryFee(double distanceKm, {String? pickupScope}) {
    if (!distanceKm.isFinite ||
        distanceKm < 0 ||
        (pickupScope != null && !['inside', 'outside'].contains(pickupScope))) {
      throw ArgumentError('Invalid delivery distance or pickup area.');
    }
    final calculated = baseDeliveryFee + (distanceKm * perKmRate);
    final minimum = pickupScope == 'outside'
        ? outsideMinimumDeliveryFee
        : minimumDeliveryFee;
    final fee = calculated < minimum ? minimum : calculated;
    return _round(fee);
  }

  static double assistanceFee(String category) => 0;

  static double serviceFee(
    double distanceKm,
    String category, {
    String? pickupScope,
  }) => deliveryFee(distanceKm, pickupScope: pickupScope);

  static double _round(double value) => (value * 100).round() / 100;
}
