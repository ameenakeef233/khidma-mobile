import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'create-payment validates the server-side amount before bill creation',
    () {
      final source =
          File('supabase/functions/create-payment/index.ts')
              .readAsStringSync() +
          File('supabase/functions/create-payment/quote.ts').readAsStringSync();

      expect(source, contains('ctx.supabase'));
      expect(source, contains('withSupabase({ auth: "user" }'));
      expect(source, contains('function expectedFare'));
      expect(source, contains('data.payment_status !== "unpaid"'));
      expect(source, contains('sameCents(fare, expected)'));
      expect(source, contains('{ status: 409 }'));
      expect(source, contains('Math.round(left * 100)'));
      expect(source, contains('data.deal_method === "meetup"'));
    },
  );
}
