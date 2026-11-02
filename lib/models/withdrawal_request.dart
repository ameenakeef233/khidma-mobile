class WithdrawalRequest {
  const WithdrawalRequest({
    required this.id,
    required this.amount,
    required this.bankName,
    required this.accountNumber,
    required this.accountHolderName,
    required this.status,
    required this.createdAt,
  });

  final String id;
  final double amount;
  final String bankName;
  final String accountNumber;
  final String accountHolderName;
  final String status;
  final DateTime createdAt;

  factory WithdrawalRequest.fromMap(Map<String, dynamic> map) {
    return WithdrawalRequest(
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