import 'withdrawal_request.dart';

class EarningEntry {
  EarningEntry.fromMap(Map<String, dynamic> row)
    : id = row['id'] as String,
      sourceType = row['source_type'] as String,
      sourceId = row['source_id'] as String,
      referenceId = row['reference_id'] as String,
      relatedOrderId = row['related_order_id'] as String?,
      title = row['title'] as String,
      customer = row['counterparty_name'] as String? ?? 'Customer',
      pickup = row['pickup'] as String?,
      destination = row['destination'] as String?,
      earned = (row['earned_amount'] as num).toDouble(),
      reimbursement = (row['reimbursement_amount'] as num?)?.toDouble() ?? 0,
      paymentMethod = row['payment_method'] as String,
      date = DateTime.parse(row['source_at'] as String);
  final String id,
      sourceType,
      sourceId,
      referenceId,
      title,
      customer,
      paymentMethod;
  final String? relatedOrderId, pickup, destination;
  final double earned, reimbursement;
  final DateTime date;
  double get amount => earned + reimbursement;
  String get methodLabel => switch (paymentMethod) {
    'toyyibpay' => 'Online · wallet credit',
    'cash' => 'Cash · already received',
    _ => 'Historical · payment method unverified',
  };
}

class EarningsDashboard {
  EarningsDashboard.fromMap(Map<String, dynamic> row)
    : summary = Map<String, dynamic>.from(row['summary'] as Map? ?? {}),
      sources = Map<String, dynamic>.from(row['sources'] as Map? ?? {}),
      entries = (row['entries'] as List? ?? [])
          .map((e) => EarningEntry.fromMap(Map<String, dynamic>.from(e)))
          .toList(),
      withdrawals = (row['withdrawals'] as List? ?? [])
          .map((e) => WithdrawalRequest.fromMap(Map<String, dynamic>.from(e)))
          .toList(),
      hasMore = row['has_more'] as bool? ?? false;
  final Map<String, dynamic> summary, sources;
  final List<EarningEntry> entries;
  final List<WithdrawalRequest> withdrawals;
  final bool hasMore;
  double amount(String key) => (summary[key] as num?)?.toDouble() ?? 0;
  double get available => amount('available');
}
