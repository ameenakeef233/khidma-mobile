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
        throw const PaymentException('Unable to create payment link.');
      }
      return url;
    } on FunctionException catch (error) {
      throw PaymentException(error.reasonPhrase ?? 'Payment error.');
    }
  }
}

class PaymentException implements Exception {
  const PaymentException(this.message);
  final String message;
}