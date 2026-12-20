import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('ToyyibPay callback keeps authenticity and replay guards in source', () {
    final source = File('supabase/functions/toyyibpay-callback/index.ts')
        .readAsStringSync();

    expect(source, contains('createHash("md5")'));
    expect(source, isNot(contains('JSON.stringify(params)')));
    expect(source, contains(r'${secret}${status}${orderId}${refno}ok'));
    expect(
      source,
      contains('return new Response("invalid callback", { status: 401 })'),
    );
    expect(source, contains('if (req.method !== "POST")'));
    expect(source, contains('.eq("payment_status", "unpaid")'));
    expect(source, contains('.eq("status", "pending_payment")'));
    expect(source, contains('.not("status", "in", "(cancelled,rejected)")'));
  });
}
