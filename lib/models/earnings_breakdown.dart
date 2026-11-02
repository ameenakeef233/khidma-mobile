class EarningsBreakdown {
  const EarningsBreakdown({
    required this.transport,
    required this.carpool,
    required this.delivery,
    required this.marketplace,
  });

  final double transport;
  final double carpool;
  final double delivery;
  final double marketplace;

  double get total => transport + carpool + delivery + marketplace;
}