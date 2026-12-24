class MarketplaceOrder {
  const MarketplaceOrder({
    required this.id,
    required this.listingId,
    required this.buyerId,
    required this.sellerId,
    required this.amount,
    required this.status,
    required this.paymentStatus,
    this.dealMethod,
    this.fulfillmentMethod,
    this.deliveryRequestId,
    required this.createdAt,
  });

  final String id;
  final String listingId;
  final String buyerId;
  final String sellerId;
  final double amount;
  final String status;
  final String paymentStatus;
  final String? dealMethod, fulfillmentMethod, deliveryRequestId;
  bool get sellerShips => dealMethod == 'cod' || fulfillmentMethod == 'seller';
  final DateTime createdAt;

  factory MarketplaceOrder.fromMap(Map<String, dynamic> map) {
    return MarketplaceOrder(
      id: map['id'] as String,
      listingId: map['listing_id'] as String,
      buyerId: map['buyer_id'] as String,
      sellerId: map['seller_id'] as String,
      amount: (map['amount'] as num).toDouble(),
      status: map['status'] as String? ?? 'pending',
      paymentStatus: map['payment_status'] as String? ?? 'unpaid',
      dealMethod: map['deal_method'] as String?,
      fulfillmentMethod: map['fulfillment_method'] as String?,
      deliveryRequestId: map['delivery_request_id'] as String?,
      createdAt: DateTime.parse(map['created_at'] as String),
    );
  }
}
