import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:fyptest/services/booking_service.dart';
import 'package:fyptest/services/campus_service.dart';
import 'package:fyptest/services/social_service.dart';
import 'package:http/http.dart' as http;

import 'carpool_service_test.dart' show clientFor;

void main() {
  test('Following recommendations remain bounded to 30 people', () async {
    final calls = <http.Request>[];
    final client = await clientFor((request) async {
      calls.add(request);
      return http.Response(
        jsonEncode({
          'people': [
            for (var i = 0; i < 31; i++) {'id': 'person-$i', 'name': 'Aina $i'},
          ],
        }),
        200,
        request: request,
        headers: {'content-type': 'application/json'},
      );
    });
    addTearDown(client.dispose);
    final people = await CampusService(client: client).followedPeople('Aina');
    expect(calls.single.url.path, '/rest/v1/rpc/social_people');
    expect(jsonDecode(calls.single.body), {
      'p_search': 'Aina',
      'p_scope': 'following',
      'p_owner': 'qa-rider',
      'p_offset': 0,
    });
    expect(people, hasLength(30));
  });

  test(
    'following activity carries the correct driver and seller ratings',
    () async {
      final client = await clientFor((r) async {
        final body = jsonDecode(r.body) as Map? ?? {};
        final value = r.url.path.endsWith('social_dashboard')
            ? {
                'activity': [
                  {'kind': 'carpool', 'user_id': 'peer'},
                  {'kind': 'listing', 'user_id': 'peer'},
                ],
              }
            : {
                'peer': {
                  'name': 'Aina',
                  'rating': body['p_role'] == 'driver' ? 4.2 : 4.8,
                  'review_count': 10,
                },
              };
        return http.Response(
          jsonEncode(value),
          200,
          request: r,
          headers: {'content-type': 'application/json'},
        );
      });
      addTearDown(client.dispose);
      final data = await SocialService(client: client).dashboard();
      final activity = socialRows(data['activity']);
      expect(activity[0]['reputation']['rating'], 4.2);
      expect(activity[1]['reputation']['rating'], 4.8);
    },
  );
  test(
    'review delegates peer, role and eligibility to the protected RPC',
    () async {
      final calls = <http.Request>[];
      final client = await clientFor((r) async {
        calls.add(r);
        return http.Response(
          jsonEncode('review-id'),
          200,
          request: r,
          headers: {'content-type': 'application/json'},
        );
      });
      addTearDown(client.dispose);
      await SocialService(client: client)
          .review('transport', 'trip', 5, '  On time  ');
      expect(calls.single.url.path, '/rest/v1/rpc/social_submit_review');
      expect(jsonDecode(calls.single.body), {
        'p_kind': 'transport',
        'p_source': 'trip',
        'p_stars': 5,
        'p_feedback': 'On time',
      });
    },
  );
  test('large reputation batches are bounded and deduplicated', () async {
    final sizes = <int>[];
    final client = await clientFor((r) async {
      expect(r.url.path, '/rest/v1/rpc/social_rank');
      final body = jsonDecode(r.body) as Map? ?? {};
      final users = body['p_users'] as List;
      sizes.add(users.length);
      expect(body['p_role'], 'seller');
      return http.Response(
        jsonEncode({
          for (final u in users)
            u: {'rating': 5, 'review_count': 1, 'score': 4.16},
        }),
        200,
        request: r,
        headers: {'content-type': 'application/json'},
      );
    });
    addTearDown(client.dispose);
    final ranks = await SocialService(client: client)
        .ranks([...List.generate(205, (i) => '$i'), '0'], role: 'seller');
    expect(sizes, [200, 5]);
    expect(ranks.length, 205);
  });
  test('following and receipts use server-authorized actions', () async {
    final calls = <http.Request>[];
    final client = await clientFor((r) async {
      calls.add(r);
      return http.Response(
        'null',
        200,
        request: r,
        headers: {'content-type': 'application/json'},
      );
    });
    addTearDown(client.dispose);
    final s = SocialService(client: client);
    await s.follow('peer', true);
    await s.follow('peer', false);
    await s.confirmReceipt('order');
    expect(calls.map((r) => r.url.path), [
      '/rest/v1/rpc/social_follow',
      '/rest/v1/rpc/social_follow',
      '/rest/v1/rpc/social_confirm_receipt',
    ]);
    expect(jsonDecode(calls[0].body), {'p_user': 'peer', 'p_follow': true});
    expect(jsonDecode(calls[1].body), {'p_user': 'peer', 'p_follow': false});
    expect(jsonDecode(calls[2].body), {'p_order': 'order'});
  });
  test(
    'enabled job discovery ranks verified passengers while excluding own jobs',
    () async {
      final client = await clientFor((r) async {
        if (r.url.path.endsWith('/social_rank'))
          return http.Response(
            jsonEncode({
              'rider-a': {'score': 4.2, 'review_count': 3, 'name': 'Aina'},
              'rider-b': {'score': 4.8, 'review_count': 30, 'name': 'Amir'},
            }),
            200,
            request: r,
            headers: {'content-type': 'application/json'},
          );
        expect(r.url.path, '/rest/v1/transport_bookings');
        expect(r.url.queryParameters['rider_id'], startsWith('neq.'));
        return http.Response(
          jsonEncode([
            for (final id in ['a', 'b'])
              {
                'id': id,
                'rider_id': 'rider-$id',
                'status': 'finding_driver',
                'payment_status': 'unpaid',
                'scheduled_at': '2026-12-14T10:00:00Z',
              },
          ]),
          200,
          request: r,
          headers: {'content-type': 'application/json'},
        );
      });
      addTearDown(client.dispose);
      final service = BookingService(
        client: client,
        updates: CampusService(
          client: client,
          invalidations: const Stream.empty(),
        ),
      );
      final jobs = await service.watchAvailableBookings().first;
      expect(jobs.map((j) => j.id), ['b', 'a']);
      expect(jobs.first.riderReputation!['name'], 'Amir');
    },
    skip: !CampusService.enabled,
  );
}
