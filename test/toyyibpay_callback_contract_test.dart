import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('callback entry point uses verified provider binding and transactional replay guards', () {
    final entry = File('supabase/functions/toyyibpay-callback/index.ts')
        .readAsStringSync();
    final source = File('supabase/functions/toyyibpay-callback/handler.ts')
        .readAsStringSync();
    final sql = File(
      'supabase/migrations/20270105000000_bound_payment_settlement.sql',
    ).readAsStringSync();
    expect(entry, contains('createCallbackHandler()'));
    expect(source, contains('createHash("md5")'));
    expect(source, contains(r'${secret}${p.status}${p.order_id}${p.refno}ok'));
    expect(source, contains('timingSafeEqual'));
    expect(source, contains('if (req.method !== "POST")'));
    expect(source, contains('p.status_id !== p.status'));
    expect(source, contains('payment_intent_for_callback'));
    expect(source, contains('getBillTransactions'));
    expect(source, contains('decimalCents(t.billpaymentAmount) === cents'));
    expect(source, contains('settle_payment_intent'));
    expect(sql, contains("payment_status='unpaid'"));
    expect(sql, contains("status='pending_payment'"));
    expect(sql, contains("b.status IN('cancelled','rejected')"));
    expect(sql, contains("'already_settled'"));
    expect(sql, contains('UNIQUE(provider_origin,transaction_id)'));
  });
}
