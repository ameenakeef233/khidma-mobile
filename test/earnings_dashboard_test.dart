import 'support/attention_fixture.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fyptest/models/earning_entry.dart';
import 'package:fyptest/pages/earnings_detail_page.dart';
import 'package:fyptest/services/earnings_service.dart';
import 'package:fyptest/widgets/attention_badge.dart';

EarningsDashboard snapshot({String status = 'approved'}) =>
    EarningsDashboard.fromMap({
      'summary': {
        'total_earned': 120,
        'available': 45,
        'total_withdrawn': status == 'processed' ? 75 : 50,
        'pending_withdrawals': 0,
        'approved_withdrawals': status == 'processed' ? 0 : 25,
        'cash_received': 20,
        'online_received': 120,
        'reimbursements': 20,
      },
      'sources': {'transport': 100, 'delivery': 20},
      'entries': [
        {
          'id': 'earning',
          'source_type': 'delivery',
          'source_id': 'delivery-001',
          'reference_id': 'delivery-001',
          'related_order_id': 'order-001',
          'title': 'Food delivery',
          'counterparty_name': 'QA Customer',
          'pickup': 'Campus cafe',
          'destination': 'Residence',
          'earned_amount': 10,
          'reimbursement_amount': 20,
          'payment_method': 'toyyibpay',
          'source_at': '2026-12-14T10:00:00Z',
        },
      ],
      'withdrawals': [
        {
          'id': 'withdrawal',
          'amount': 25,
          'bank_name': 'QA Bank',
          'account_number': '12345678',
          'account_holder_name': 'QA Driver',
          'status': status,
          'created_at': '2026-12-14T10:00:00Z',
          'approved_at': '2026-12-14T11:00:00Z',
          'review_note': 'Bank details checked',
          'payout_reference': status == 'processed' ? 'BANK-001' : null,
        },
      ],
      'has_more': false,
    });

class FixtureEarnings implements EarningsService {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
  final changes = StreamController<EarningsDashboard>.broadcast();
  int submissions = 0;
  @override
  Stream<EarningsDashboard> watchDashboard({String? source}) async* {
    yield snapshot();
    yield* changes.stream;
  }

  @override
  Future<void> requestWithdrawal({
    required double amount,
    required String bankName,
    required String accountNumber,
    required String accountHolderName,
    String? requestKey,
  }) async {
    submissions++;
  }
}

void main() {
  testWidgets(
    'driver sees references and item reimbursement for incoming money',
    (tester) async {
      final service = FixtureEarnings();
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await service.changes.close();
      });
      await tester.pumpWidget(
        MaterialApp(home: EarningsDetailPage(service: service)),
      );
      await tester.pumpAndSettle();

      expect(find.text('RM 45.00'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Food delivery'),
        400,
        scrollable: find
            .descendant(
              of: find.byType(ListView).first,
              matching: find.byType(Scrollable),
            )
            .first,
      );

      await tester.tap(find.text('Food delivery'));
      await tester.pumpAndSettle();

      expect(find.text('delivery-001'), findsOneWidget);
      expect(find.text('order-001'), findsOneWidget);
      expect(find.text('Item cost reimbursement'), findsOneWidget);
      expect(find.text('RM 20.00'), findsOneWidget);
      expect(find.text('Open trip / order'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'withdrawal form validates before sending and submits a single request',
    (tester) async {
      final service = FixtureEarnings();
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await service.changes.close();
      });
      await tester.pumpWidget(
        MaterialApp(home: EarningsDetailPage(service: service)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Request withdrawal').first);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Submit request'));
      await tester.tap(find.text('Submit request'));
      await tester.pumpAndSettle();
      expect(service.submissions, 0);
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), '25.00');
      await tester.enterText(fields.at(1), 'QA Bank');
      await tester.enterText(fields.at(2), '12345678');
      await tester.enterText(fields.at(3), 'QA Driver');
      await tester.ensureVisible(find.text('Submit request'));
      await tester.tap(find.text('Submit request'));
      await tester.pumpAndSettle();
      expect(service.submissions, 1);
      expect(
        find.text('Withdrawal submitted for admin review.'),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets('approval is distinct from paid transfer and updates live', (
    tester,
  ) async {
    final service = FixtureEarnings();
    final attention = AttentionFixture({'withdrawals': 1});
    addTearDown(attention.changes.close);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await service.changes.close();
    });
    await tester.pumpWidget(
      MaterialApp(
        home: EarningsDetailPage(service: service, attentionService: attention),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Withdrawals'));
    await tester.pumpAndSettle();
    expect(find.text('Approved'), findsOneWidget);
    expect(
      tester
          .widget<AttentionBadge>(
            find.ancestor(
              of: find.text('Withdrawals'),
              matching: find.byType(AttentionBadge),
            ),
          )
          .count,
      0,
    );
    expect(find.text('Paid out'), findsNothing);
    expect(find.text('Cancel request'), findsNothing);
    await tester.tap(find.text('View details'));
    await tester.pumpAndSettle();
    service.changes.add(snapshot(status: 'processed'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(find.text('Paid out'), findsNWidgets(2));
    await tester.pump();
    expect(
      tester
          .widget<AttentionBadge>(
            find.ancestor(
              of: find.text('Withdrawals'),
              matching: find.byType(AttentionBadge),
            ),
          )
          .count,
      0,
    );
    expect(find.text('Transfer reference'), findsOneWidget);
    expect(find.text('BANK-001'), findsOneWidget);
    expect(find.text('•••• 5678'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('balance breakdown keeps secondary totals off the main screen', (
    tester,
  ) async {
    final service = FixtureEarnings();
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await service.changes.close();
    });
    await tester.pumpWidget(
      MaterialApp(home: EarningsDetailPage(service: service)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Cash received'), findsNothing);
    expect(find.text('Item reimbursements'), findsNothing);
    await tester.tap(find.text('Total earned'));
    await tester.pumpAndSettle();
    expect(find.text('Balance breakdown'), findsOneWidget);
    expect(find.text('Cash received'), findsOneWidget);
    expect(find.text('Online received'), findsOneWidget);
    expect(find.text('Item reimbursements'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('earnings fits narrow screens with large text', (tester) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final service = FixtureEarnings();
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await service.changes.close();
    });
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(1.8)),
          child: child!,
        ),
        home: EarningsDetailPage(service: service),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
