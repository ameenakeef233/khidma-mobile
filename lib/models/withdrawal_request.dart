class WithdrawalRequest {
  const WithdrawalRequest({
    required this.id,
    required this.amount,
    required this.bankName,
    required this.accountNumber,
    required this.accountHolderName,
    required this.status,
    required this.createdAt,
    this.approvedAt,
    this.processedAt,
    this.reviewNote,
    this.payoutReference,
  });

  final String id;
  final double amount;
  final String bankName;
  final String accountNumber;
  final String accountHolderName;
  final String status;
  final DateTime createdAt;
  final DateTime? approvedAt, processedAt;
  final String? reviewNote, payoutReference;
  String get statusLabel => status == 'processed'
      ? 'Paid out'
      : status[0].toUpperCase() + status.substring(1);
  String get maskedAccount => accountNumber.length > 4
      ? '•••• ${accountNumber.substring(accountNumber.length - 4)}'
      : accountNumber;

  factory WithdrawalRequest.fromMap(Map<String, dynamic> map) {
    return WithdrawalRequest(
      approvedAt: DateTime.tryParse(map['approved_at'] as String? ?? ''),
      processedAt: DateTime.tryParse(map['processed_at'] as String? ?? ''),
      reviewNote: map['review_note'] as String?,
      payoutReference: map['payout_reference'] as String?,
      id: map['id'] as String,
      amount: (map['amount'] as num).toDouble(),
      bankName: map['bank_name'] as String? ?? '',
      accountNumber: map['account_number'] as String? ?? '',
      accountHolderName: map['account_holder_name'] as String? ?? '',
      status: map['status'] as String? ?? 'pending',
      createdAt: DateTime.parse(map['created_at'] as String),
    );
  }
}
