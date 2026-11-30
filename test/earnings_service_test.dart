import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:fyptest/services/earnings_service.dart';

import 'carpool_service_test.dart' show clientFor;

void main() {
  test('earnings only count paid completed journeys', () async {
    final client = await clientFor((request) async {
      final path = request.url.path;
      if (path.endsWith('/transport_bookings')) {
        expect(request.url.queryParameters['status'], 'eq.completed');
        return _json(request, [
          {'fare': 10, 'status': 'completed', 'payment_status': 'paid'},
        ]);
      }
      if (path.endsWith('/delivery_requests')) {
        expect(request.url.queryParameters['status'], 'eq.completed');
        return _json(request, [
          {'fare': 8, 'status': 'completed', 'payment_status': 'paid'},
        ]);
      }
      if (path.endsWith('/carpool_bookings')) {
        expect(request.url.queryParameters['status'], 'eq.completed');
        return _json(request, [
          {
            'seats_requested': 2,
            'status': 'completed',
            'payment_status': 'paid',
            'carpool_rides': {'price_per_seat': 4, 'driver_id': 'qa-rider'},
          },
        ]);
      }
      if (path.endsWith('/marketplace_orders')) {
        return _json(request, [
          {'amount': 5, 'status': 'pending', 'payment_status': 'paid'},
        ]);
      }
      throw StateError('Unexpected request: $path');
    });
    addTearDown(client.dispose);

    final total = await EarningsService(client: client).getTotalEarned();
    expect(total, 31); // 10 + 8 + (2 * 4) + 5
  });

  test('invalid withdrawals are rejected before a database write', () async {
    final client = await clientFor(
      (request) async => throw StateError('Unexpected request: ${request.url}'),
    );
    addTearDown(client.dispose);
    final service = EarningsService(client: client);

    await expectLater(
      service.requestWithdrawal(
        amount: double.nan,
        bankName: 'Bank',
        accountNumber: '1234',
        accountHolderName: 'QA',
      ),
      throwsA(isA<EarningsException>()),
    );
    await expectLater(
      service.requestWithdrawal(
        amount: 10,
        bankName: 'Bank',
        accountNumber: 'abc',
        accountHolderName: 'QA',
      ),
      throwsA(isA<EarningsException>()),
    );
  });

  test('withdrawal cancellation is scoped to the owner pending row', () async {
    final calls = <http.Request>[];
    final client = await clientFor((request) async {
      calls.add(request);
      return http.Response(
        jsonEncode({
          'message': 'Pengeluaran ini tidak lagi menunggu tindakan.',
        }),
        400,
        request: request,
        headers: {'content-type': 'application/json'},
      );
    });
    addTearDown(client.dispose);

    await expectLater(
      EarningsService(client: client).cancelWithdrawal('other-user-request'),
      throwsA(isA<EarningsException>()),
    );
    expect(calls, hasLength(1));
    expect(calls.single.url.path, '/rest/v1/rpc/cancel_withdrawal');
    expect(jsonDecode(calls.single.body), {
      'p_request_id': 'other-user-request',
    });
  });

  test('server rejects withdrawal above available earnings', () async {
    final client = await clientFor((request) async {
      expect(request.url.path, '/rest/v1/rpc/request_withdrawal');
      return http.Response(
        jsonEncode({'message': 'Baki pendapatan tidak mencukupi.'}),
        400,
        request: request,
        headers: {'content-type': 'application/json'},
      );
    });
    addTearDown(client.dispose);
    await expectLater(
      EarningsService(client: client).requestWithdrawal(
        amount: 8,
        bankName: 'Bank',
        accountNumber: '1234',
        accountHolderName: 'QA',
      ),
      throwsA(
        isA<EarningsException>().having(
          (e) => e.message,
          'message',
          'Baki pendapatan tidak mencukupi.',
        ),
      ),
    );
  });

  test(
    'valid withdrawal delegates balance enforcement to protected RPC',
    () async {
      late http.Request sent;
      final client = await clientFor((request) async {
        sent = request;
        return http.Response(
          jsonEncode('qa-withdrawal'),
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      });
      addTearDown(client.dispose);

      await EarningsService(client: client).requestWithdrawal(
        amount: 8,
        bankName: 'Bank',
        accountNumber: '1234',
        accountHolderName: 'QA',
      );
      expect(sent.url.path, '/rest/v1/rpc/request_withdrawal');
      expect(jsonDecode(sent.body), {
        'p_amount': 8,
        'p_bank_name': 'Bank',
        'p_account_number': '1234',
        'p_account_holder_name': 'QA',
      });
    },
  );
}

http.Response _json(http.Request request, Object body) => http.Response(
  jsonEncode(body),
  200,
  request: request,
  headers: {'content-type': 'application/json'},
);
