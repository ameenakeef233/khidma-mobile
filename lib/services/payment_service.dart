import 'package:supabase_flutter/supabase_flutter.dart';

class PaymentService {
  PaymentService({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  Future<String> createPaymentUrl({
    required String bookingId,
    required double fare,
  }) async {
    try {
      final response = await _client.functions.invoke(
        'create-payment',
        body: {'bookingId': bookingId, 'fare': fare},
      );
      final data = response.data as Map<String, dynamic>?;
      final url = data?['paymentUrl'] as String?;
      if (url == null) {
        throw const PaymentException('Gagal jana pautan bayaran.');
      }
      return url;
    } on FunctionException catch (error) {
      throw PaymentException(error.reasonPhrase ?? 'Ralat pembayaran.');
    }
  }
}

class PaymentException implements Exception {
  const PaymentException(this.message);
  final String message;
}