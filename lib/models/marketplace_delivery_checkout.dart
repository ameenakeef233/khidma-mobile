/// A persisted checkout quote, used when payment opening was interrupted.
class MarketplaceDeliveryCheckout {
  const MarketplaceDeliveryCheckout({
    required this.orderId,
    required this.deliveryRequestId,
    required this.total,
    required this.awaitingPayment,
  });

  final String orderId;
  final String deliveryRequestId;
  final double total;
  final bool awaitingPayment;
}
