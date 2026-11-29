import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/withdrawal_request.dart';

class EarningsService {
  EarningsService({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  Future<EarningsBreakdown> getEarningsBreakdown() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      return const EarningsBreakdown(
        transport: 0,
        carpool: 0,
        delivery: 0,
        marketplace: 0,
      );
    }

    double transport = 0;
    final transportRows = await _client
        .from('transport_bookings')
        .select('fare')
        .eq('driver_id', userId)
        .eq('payment_status', 'paid')
        .eq('status', 'completed');
    for (final row in transportRows as List) {
      transport += (row['fare'] as num).toDouble();
    }

    double delivery = 0;
    final deliveryRows = await _client
        .from('delivery_requests')
        .select('fare')
        .eq('driver_id', userId)
        .eq('payment_status', 'paid')
        .eq('status', 'completed');
    for (final row in deliveryRows as List) {
      delivery += (row['fare'] as num).toDouble();
    }

    double carpool = 0;
    final carpoolRows = await _client
        .from('carpool_bookings')
        .select(
          'seats_requested, carpool_rides!inner(price_per_seat, driver_id)',
        )
        .eq('payment_status', 'paid')
        .eq('status', 'completed')
        .eq('carpool_rides.driver_id', userId);
    for (final row in carpoolRows as List) {
      final seats = row['seats_requested'] as int;
      final pricePerSeat = (row['carpool_rides']['price_per_seat'] as num)
          .toDouble();
      carpool += seats * pricePerSeat;
    }

    double marketplace = 0;
    final marketplaceRows = await _client
        .from('marketplace_orders')
        .select('amount')
        .eq('seller_id', userId)
        .eq('payment_status', 'paid');
    for (final row in marketplaceRows as List) {
      marketplace += (row['amount'] as num).toDouble();
    }

    return EarningsBreakdown(
      transport: transport,
      carpool: carpool,
      delivery: delivery,
      marketplace: marketplace,
    );
  }

  Future<double> getTotalEarned() async {
    final breakdown = await getEarningsBreakdown();
    return breakdown.total;
  }

  Future<double> getTotalClaimed() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return 0;
    final rows = await _client
        .from('withdrawal_requests')
        .select('amount')
        .eq('driver_id', userId)
        .inFilter('status', ['pending', 'processed']);
    double total = 0;
    for (final row in rows as List) {
      total += (row['amount'] as num).toDouble();
    }
    return total;
  }

  Future<void> requestWithdrawal({
    required double amount,
    required String bankName,
    required String accountNumber,
    required String accountHolderName,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw const EarningsException('Sila log masuk semula.');
    }
    if (!amount.isFinite ||
        amount <= 0 ||
        bankName.trim().isEmpty ||
        !RegExp(r'^\d+$').hasMatch(accountNumber.trim()) ||
        accountHolderName.trim().isEmpty) {
      throw const EarningsException(
        'Sila masukkan maklumat pengeluaran yang sah.',
      );
    }
    try {
      final earned = await getTotalEarned();
      final claimed = await getTotalClaimed();
      final available = (earned - claimed).clamp(0, double.infinity).toDouble();
      if (amount > available) {
        throw const EarningsException('Baki pendapatan tidak mencukupi.');
      }
      await _client.from('withdrawal_requests').insert({
        'driver_id': userId,
        'amount': amount,
        'bank_name': bankName,
        'account_number': accountNumber,
        'account_holder_name': accountHolderName,
        'status': 'pending',
      });
    } on PostgrestException catch (error) {
      throw EarningsException(error.message);
    }
  }

  Future<void> cancelWithdrawal(String requestId) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw const EarningsException('Sila log masuk semula.');
    }
    try {
      final rows = await _client
          .from('withdrawal_requests')
          .update({'status': 'cancelled'})
          .eq('id', requestId)
          .eq('driver_id', userId)
          .eq('status', 'pending')
          .select('id');
      if ((rows as List).isEmpty) {
        throw const EarningsException(
          'Pengeluaran ini tidak lagi menunggu tindakan.',
        );
      }
    } on PostgrestException catch (error) {
      throw EarningsException(error.message);
    }
  }

  Stream<List<WithdrawalRequest>> watchMyWithdrawals() {
    final userId = _client.auth.currentUser?.id;
    return _client
        .from('withdrawal_requests')
        .stream(primaryKey: ['id'])
        .eq('driver_id', userId ?? '')
        .order('created_at', ascending: false)
        .map((rows) => rows.map(WithdrawalRequest.fromMap).toList());
  }
}

class EarningsException implements Exception {
  const EarningsException(this.message);
  final String message;
}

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
