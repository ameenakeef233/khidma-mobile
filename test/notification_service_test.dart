import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:fyptest/services/notification_service.dart';

import 'carpool_service_test.dart' show clientFor;

void main() {
  test(
    'notification mutations stay scoped to the authenticated owner',
    () async {
      final calls = <http.Request>[];
      final client = await clientFor((request) async {
        calls.add(request);
        return http.Response(
          '[]',
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      });
      addTearDown(client.dispose);

      final service = NotificationService(client: client);
      await service.markAsRead('notification-id');
      await service.deleteNotification('notification-id');

      expect(calls, hasLength(2));
      expect(calls[0].url.queryParameters['user_id'], 'eq.qa-rider');
      expect(jsonDecode(calls[0].body), {'is_read': true});
      expect(calls[1].url.queryParameters['user_id'], 'eq.qa-rider');
    },
  );
}
