import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/withdrawal_request.dart';
import '../models/earning_entry.dart';
import '../models/earnings_breakdown.dart';
import 'campus_service.dart';
export '../models/earnings_breakdown.dart';

class EarningsService {
  EarningsService({SupabaseClient? client, CampusService? updates})
    : _client = client ?? Supabase.instance.client,
      _updates =
          updates ?? CampusService(client: client ?? Supabase.instance.client);

  final SupabaseClient _client;
  final CampusService _updates;

  Future<EarningsDashboard> getDashboard({
    int offset = 0,
    String? source,
  }) async {
    try {
      final result = await _client.rpc(
        'earnings_dashboard',
        params: {'p_limit': 50, 'p_offset': offset, 'p_source': source},
      );
      return EarningsDashboard.fromMap(
        Map<String, dynamic>.from(result as Map),
      );
    } on PostgrestException catch (e) {
      throw EarningsException(e.message);
    }
  }

  Stream<EarningsDashboard> watchDashboard({String? source}) =>
      _updates.watch(() => getDashboard(source: source));

  Future<EarningsBreakdown> getEarningsBreakdown() async {
    final dashboard = await getDashboard();
    double value(String key) =>
        (dashboard.sources[key] as num?)?.toDouble() ?? 0;
    return EarningsBreakdown(
      transport: value('transport'),
      carpool: value('carpool'),
      delivery: value('delivery'),
      marketplace: value('marketplace'),
    );
  }

  Future<double> getTotalEarned() async =>
      (await getDashboard()).amount('total_earned');
  Future<double> getTotalClaimed() async {
    final d = await getDashboard();
    return d.amount('pending_withdrawals') +
        d.amount('approved_withdrawals') +
        d.amount('total_withdrawn');
  }

  Future<void> requestWithdrawal({
    required double amount,
    required String bankName,
    required String accountNumber,
    required String accountHolderName,
    String? requestKey,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw const EarningsException('Please sign in again.');
    }
    if (!amount.isFinite ||
        amount <= 0 ||
        bankName.trim().isEmpty ||
        !RegExp(r'^\d{4,34}$').hasMatch(accountNumber.trim()) ||
        accountHolderName.trim().isEmpty) {
      throw const EarningsException('Enter valid withdrawal details.');
    }
    try {
      // Balance calculation and insertion are performed by one protected
      // backend transaction. Client-side totals are presentation-only and can
      // be stale when two withdrawal requests are submitted together.
      await _client.rpc(
        'request_withdrawal',
        params: {
          'p_amount': amount,
          'p_bank_name': bankName,
          'p_account_number': accountNumber,
          'p_account_holder_name': accountHolderName,
          'p_request_key': requestKey ?? campusRequestId(),
        },
      );
    } on PostgrestException catch (error) {
      throw EarningsException(error.message);
    } catch (_) {
      throw const EarningsException(
        'Unable to confirm the request. Check your connection and retry; the same request will not be submitted twice.',
      );
    }
  }

  Future<void> cancelWithdrawal(String requestId) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw const EarningsException('Please sign in again.');
    }
    try {
      await _client.rpc(
        'cancel_withdrawal',
        params: {'p_request_id': requestId},
      );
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
