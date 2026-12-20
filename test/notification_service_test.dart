import 'dart:convert';
import 'dart:async';
import 'package:fyptest/services/campus_service.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:fyptest/services/notification_service.dart';

import 'carpool_service_test.dart' show clientFor;

void main() {
  test('unread badge refreshes to zero after notifications are read', () async {
    var unread = true;
    final client = await clientFor((request) async {
      expect(request.url.queryParameters['user_id'], 'eq.qa-rider');
      expect(request.url.queryParameters['is_read'], 'eq.false');
      if (request.method == 'PATCH') unread = false;
      return http.Response(request.method == 'GET' && unread ? '[{"id":"a"},{"id":"b"}]' : '[]', 200,
        request: request, headers: {'content-type':'application/json'});
    });
    addTearDown(client.dispose);
    final changes = StreamController<void>.broadcast();
    addTearDown(changes.close);
    final service = NotificationService(client: client,
      updates: CampusService(client: client, invalidations: changes.stream));
    final unreadCounts = StreamIterator(service.watchUnreadCount(includeMessages: false));
    addTearDown(unreadCounts.cancel);
    expect(await unreadCounts.moveNext(), isTrue);
    expect(unreadCounts.current, 2);
    await service.markAllAsRead();
    changes.add(null);
    expect(await unreadCounts.moveNext(), isTrue);
    expect(unreadCounts.current, 0);
  });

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
