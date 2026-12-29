import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:fyptest/services/driver_status_service.dart';

import 'carpool_service_test.dart' show clientFor;

void main() {
  test('location update targets authenticated profile', () async {
    final calls = <http.Request>[];
    final client = await clientFor((request) async {
      calls.add(request);
      return http.Response('', 204, request: request);
    });
    addTearDown(client.dispose);
    await DriverStatusService(client: client).updateMyLocation(2.3, 102.4);
    expect(calls, hasLength(1));
    expect(calls.single.method, 'PATCH');
    expect(calls.single.url.path, '/rest/v1/profiles');
    expect(calls.single.url.queryParameters['id'], 'eq.qa-rider');
    expect(jsonDecode(calls.single.body), {
      'current_lat': 2.3,
      'current_lng': 102.4,
    });
  });

  test('invalid coordinates never reach database', () async {
    final calls = <http.Request>[];
    final client = await clientFor((request) async {
      calls.add(request);
      return http.Response('', 204, request: request);
    });
    addTearDown(client.dispose);
    final service = DriverStatusService(client: client);
    await service.updateMyLocation(double.nan, 102);
    await service.updateMyLocation(2, double.infinity);
    await service.updateMyLocation(91, 102);
    await service.updateMyLocation(2, -181);
    expect(calls, isEmpty);
  });
  test('driver tracking uses the participant-scoped RPC', () async {
    final calls = <http.Request>[];
    final client = await clientFor((r) async {
      calls.add(r);
      return http.Response(
        jsonEncode({'lat': 2.2, 'lng': 102.4}),
        200,
        headers: {'content-type': 'application/json'},
        request: r,
      );
    });
    addTearDown(client.dispose);
    final point = await DriverStatusService(client: client)
        .watchDriverLocation('assigned-driver')
        .first;
    expect(point, {'lat': 2.2, 'lng': 102.4});
    expect(calls.single.url.path, '/rest/v1/rpc/driver_location');
    expect(jsonDecode(calls.single.body), {'p_driver': 'assigned-driver'});
  });
}
