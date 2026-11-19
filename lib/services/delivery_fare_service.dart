abstract final class DeliveryFareService {
  static const baseDeliveryFee = 2.00;
  static const perKmRate = 0.50;
  static const minimumDeliveryFee = 3.00;
  static const shoppingAssistanceFee = 2.00;

  static double deliveryFee(double distanceKm) {
    final calculated = baseDeliveryFee + (distanceKm * perKmRate);
    final fee = calculated < minimumDeliveryFee ? minimumDeliveryFee : calculated;
    return _round(fee);
  }

  static double assistanceFee(String category) =>
      category == 'food' || category == 'essentials'
          ? shoppingAssistanceFee
          : 0.0;

  static double serviceFee(double distanceKm, String category) =>
      _round(deliveryFee(distanceKm) + assistanceFee(category));

  static double _round(double value) => double.parse(value.toStringAsFixed(2));
}
