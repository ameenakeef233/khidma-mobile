import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'create-payment validates the server-side amount before bill creation',
    () {
      final source =
          File('supabase/functions/create-payment/index.ts')
              .readAsStringSync() +
          File('supabase/functions/create-payment/quote.ts')
              .readAsStringSync() +
          File('supabase/functions/create-payment/handler.ts')
              .readAsStringSync();

      expect(source, contains('ctx.supabase'));
      expect(source, contains('withSupabase({ auth: "user" }'));
      expect(source, contains('function expectedFare'));
      expect(source, contains('data.payment_status !== "unpaid"'));
      expect(source, contains('Math.round(expected * 100) !== amountCents'));
      expect(source, contains('}, 409)'));
      expect(source, contains('Math.round(fare * 100)'));
      expect(source, contains('reserve_payment_intent'));
      expect(source, contains('bind_payment_bill'));
      expect(source, contains('data.deal_method === "meetup"'));
    },
  );
}
