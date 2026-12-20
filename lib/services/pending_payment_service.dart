import 'package:supabase_flutter/supabase_flutter.dart';

import 'campus_service.dart';

bool hasPendingPayment(String status, String paymentStatus) =>
    {'unpaid', 'pending', 'failed'}.contains(paymentStatus) &&
    !{'finding_driver', 'cancelled', 'rejected', 'expired'}.contains(status);

class PendingPayments {
  const PendingPayments({
    this.rides = 0,
    this.carpool = 0,
    this.delivery = 0,
    this.market = 0,
  });
  final int rides, carpool, delivery, market;
  int get total => rides + carpool + delivery + market;
}

class PendingPaymentService {
  PendingPaymentService({SupabaseClient? client, CampusService? updates})
    : _client = client ?? Supabase.instance.client,
      _updates =
          updates ?? CampusService(client: client ?? Supabase.instance.client);
  final SupabaseClient _client;
  final CampusService _updates;

  Stream<PendingPayments> watch() => _updates.watch(() async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) return const PendingPayments();
    final rows = await Future.wait([
      _client
          .from('transport_bookings')
          .select('status,payment_status')
          .eq('rider_id', uid),
      _client
          .from('carpool_bookings')
          .select('status,payment_status,carpool_rides(status,departure_at)')
          .eq('rider_id', uid),
      _client
          .from('delivery_requests')
          .select('status,payment_status')
          .eq('rider_id', uid),
      _client
          .from('marketplace_orders')
          .select('status,payment_status,deal_method')
          .eq('buyer_id', uid),
    ]);
    int count(List<Map<String, dynamic>> items, {bool carpool = false}) =>
        items.where((row) {
          var status = row['status'] as String? ?? 'pending';
          if (carpool && status == 'accepted') {
            final ride = row['carpool_rides'] as Map?;
            if (ride == null) return false;
            final rideStatus = ride['status'] as String? ?? '';
            if ({'completed', 'cancelled', 'expired'}.contains(rideStatus)) {
              status = rideStatus;
            } else if ({'open', 'full'}.contains(rideStatus)) {
              final departure = DateTime.tryParse(
                ride['departure_at'] as String? ?? '',
              );
              if (departure != null && !departure.isAfter(DateTime.now())) {
                return false;
              }
            }
          }
          return hasPendingPayment(
            status,
            row['payment_status'] as String? ?? 'unpaid',
          );
        }).length;
    return PendingPayments(
      rides: count(rows[0]),
      carpool: count(rows[1], carpool: true),
      delivery: count(rows[2]),
      market: count(rows[3].where((r) => r['deal_method'] != null).toList()),
    );
  });
}
