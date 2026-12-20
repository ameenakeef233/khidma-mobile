import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fyptest/models/payment_quote.dart';
import 'package:fyptest/pages/payment_review_page.dart';
import 'package:fyptest/services/payment_service.dart';
import 'package:fyptest/widgets/khidma_theme.dart';

const quote = PaymentQuote(
  reference: 'market:order',
  title: 'Marketplace delivery',
  lines: [PaymentLine('Textbook', 25), PaymentLine('Delivery fee', 4.5)],
  details: {'Pickup': 'Library', 'Destination': 'Student residence'},
);

void main() {
  for (final scale in [1.0, 2.0]) {
    testWidgets(
      'review shows complete quote before confirming at text scale $scale',
      (tester) async {
        tester.view.physicalSize = const Size(320, 740);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        var calls = 0;
        final complete = Completer<void>();
        await tester.pumpWidget(
          MaterialApp(
            theme: KhidmaTheme.light(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: PaymentReviewPage(
              loadQuote: () async => quote,
              onConfirm: (reviewed) async {
                expect(reviewed.total, 29.5);
                calls++;
                await complete.future;
              },
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(calls, 0);
        expect(find.text('Library'), findsOneWidget);
        expect(find.text('Student residence'), findsOneWidget);
        expect(find.text('Textbook'), findsOneWidget);
        expect(find.text('RM 25.00'), findsOneWidget);
        expect(find.text('RM 4.50'), findsOneWidget);
        await tester.scrollUntilVisible(find.text('Confirm & pay'), 200);
        expect(find.text('RM 29.50'), findsOneWidget);
        await tester.tap(find.text('Confirm & pay'));
        await tester.pump();
        expect(calls, 1);
        expect(
          tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
          isNull,
        );
        complete.complete();
        await tester.pumpAndSettle();
        expect(calls, 1);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('leaving the review creates no payment or order', (tester) async {
    var confirmations = 0;
    bool? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              child: const Text('Review'),
              onPressed: () async {
                result = await reviewPayment(
                  context,
                  loadQuote: () async => quote,
                  onConfirm: (_) async {
                    confirmations++;
                  },
                );
              },
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Review'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Back'), 160);
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();
    expect(result, false);
    expect(confirmations, 0);
    expect(find.text('Review'), findsOneWidget);
  });

  testWidgets('load and payment failures retain review with safe retry', (
    tester,
  ) async {
    var reads = 0, confirmations = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: PaymentReviewPage(
          loadQuote: () async {
            if (++reads == 1) throw const PaymentException('Connection lost');
            return quote;
          },
          onConfirm: (_) async {
            confirmations++;
            throw const PaymentException('Unable to open bank');
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Connection lost'), findsOneWidget);
    expect(find.text('Confirm & pay'), findsNothing);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Confirm & pay'), 200);
    await tester.tap(find.text('Confirm & pay'));
    await tester.pumpAndSettle();
    expect(find.text('Unable to open bank'), findsOneWidget);
    expect(find.text('RM 29.50'), findsOneWidget);
    expect(confirmations, 1);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNotNull,
    );
  });
}
