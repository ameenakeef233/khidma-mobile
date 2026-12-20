// Local simulator acceptance harness. Uses only synthetic bookings and an
// in-memory HTTP backend; it cannot contact the hosted Supabase project.
// Run with --dart-define-from-file containing KHIDMA_JASIN_FIXTURE (public JSON).
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:fyptest/models/selected_location.dart';
import 'package:fyptest/models/delivery_request.dart';
import 'package:fyptest/pages/campus_radar_page.dart';
import 'package:fyptest/pages/delivery_request_page.dart';
import 'package:fyptest/services/campus_service.dart';
import 'package:fyptest/services/delivery_service.dart';
import 'package:fyptest/services/places_service.dart';
import 'package:fyptest/services/routes_service.dart';
import 'package:fyptest/widgets/app_overlay.dart';
import 'package:fyptest/widgets/khidma_theme.dart';

class JasinSimulatorBackend {
  JasinSimulatorBackend(this.data);
  final Map<String, dynamic> data;
  final changes = StreamController<void>.broadcast();
  late final client = SupabaseClient(
    'https://local-qa.invalid',
    'synthetic-key',
    authOptions: const AuthClientOptions(autoRefreshToken: false),
    httpClient: MockClient(handle),
  );
  Map<String, dynamic>? booking;
  int seats = 3, foodCount = 12;
  bool sold = false, offline = false, failNextBooking = false;
  void notify() => changes.add(null);
  DeliveryService deliveryService() => _Delivery(this);
  PlacesService placesService() => _Places(this);
  List<Map<String, dynamic>> get radar => [
    if (seats > 0)
      {
        'id': '10000000-0000-0000-0000-000000000001',
        'kind': 'carpool',
        'resource_id': '10000000-0000-0000-0000-000000000001',
        'title': 'Available carpool',
        'lat': 2.2213407,
        'lng': 102.4531015,
        'details': {
          'pickup': 'UiTM Jasin main gate',
          'destination': 'Merlimau town centre',
          'departure_at': DateTime.now()
              .add(const Duration(hours: 1))
              .toUtc()
              .toIso8601String(),
          'fare': 4,
          'seats_remaining': seats,
        },
      },
    if (!sold)
      {
        'id': '20000000-0000-0000-0000-000000000001',
        'kind': 'listing',
        'resource_id': '20000000-0000-0000-0000-000000000001',
        'title': 'Engineering textbook',
        'lat': 2.22657,
        'lng': 102.45464,
        'details': {
          'price': 25,
          'description': 'Second edition, good condition',
          'meetup': 'UiTM Jasin public library entrance',
        },
      },
    {
      'id': '50000000-0000-0000-0000-000000000001',
      'kind': 'food',
      'resource_id': null,
      'title': 'Kafetaria UiTM Jasin',
      'lat': data['restaurants'][0]['latitude'],
      'lng': data['restaurants'][0]['longitude'],
      'details': {
        'completed_requests': foodCount,
        'popular_items': [
          {'name': 'chicken rice', 'requests': foodCount - 3},
          {'name': 'iced tea', 'requests': 6},
        ],
      },
    },
  ];
  Future<http.Response> handle(http.Request r) async {
    final path = r.url.path;
    Object result = [];
    int status = 200;
    if (path.endsWith('/rpc/campus_radar_version')) {
      result = 3;
    } else if (path.endsWith('/campus_delivery_area')) {
      result = r.headers['Accept']?.contains('object') == true
          ? data['area']
          : [data['area']];
    } else if (path.endsWith('/rpc/campus_radar')) {
      if (offline) {
        status = 503;
        result = {'message': 'Local QA offline case'};
      } else {
        final bounds = jsonDecode(r.body);
        debugPrint('LOCAL_QA_RADAR_BOUNDS: $bounds');
        result = radar
            .where(
              (row) =>
                  (row['lat'] as num) >= bounds['p_south'] &&
                  (row['lat'] as num) <= bounds['p_north'] &&
                  (row['lng'] as num) >= bounds['p_west'] &&
                  (row['lng'] as num) <= bounds['p_east'],
            )
            .toList();
      }
    } else if (path.endsWith('/functions/v1/compute-route')) {
      result = {'distanceKm': 2.4, 'duration': '6 min', 'encodedPolyline': ''};
    } else if (path.endsWith('/delivery_requests') && r.method == 'POST') {
      if (failNextBooking) {
        failNextBooking = false;
        status = 400;
        result = {
          'code': 'P0001',
          'message': 'Local QA retryable booking failure',
        };
      } else {
        booking = {
          ...jsonDecode(r.body),
          'id': '40000000-0000-0000-0000-000000000001',
          'status': 'finding_driver',
          'payment_status': 'unpaid',
          'created_at': DateTime.now().toUtc().toIso8601String(),
        };
        result = {'id': booking!['id']};
        notify();
      }
    } else if (path.endsWith('/delivery_requests')) {
      result = booking == null ? [] : [booking];
    }
    return http.Response(
      jsonEncode(result),
      status,
      request: r,
      headers: {'content-type': 'application/json'},
    );
  }

  Future<void> signIn() async {
    final payload = base64Url
        .encode(
          utf8.encode(
            jsonEncode({
              'exp': 4102444800,
              'sub': '00000000-0000-0000-0000-000000000001',
            }),
          ),
        )
        .replaceAll('=', '');
    await client.auth.recoverSession(
      jsonEncode({
        'access_token': 'e30.$payload.synthetic',
        'refresh_token': 'synthetic',
        'token_type': 'bearer',
        'expires_in': 3600,
        'user': {
          'id': '00000000-0000-0000-0000-000000000001',
          'app_metadata': {},
          'user_metadata': {},
          'aud': 'authenticated',
          'created_at': '2026-01-01T00:00:00Z',
        },
      }),
    );
  }

  void scenario(String value) {
    switch (value) {
      case 'Seats: 1':
        seats = 1;
      case 'Full and sold':
        seats = 0;
        sold = true;
      case 'Complete food request':
        foodCount++;
      case 'Reset public results':
        seats = 3;
        sold = false;
        offline = false;
        foodCount = 12;
      case 'Fail next booking':
        failNextBooking = true;
      case 'Radar offline':
        offline = true;
      case 'Radar online':
        offline = false;
      case 'Accept delivery':
        booking?['status'] = 'accepted';
      case 'Complete delivery':
        booking?['status'] = 'completed';
        foodCount++;
    }
    notify();
  }
}

class _Delivery extends DeliveryService {
  _Delivery(this.backend) : super(client: backend.client);
  final JasinSimulatorBackend backend;
  @override
  Stream<DeliveryRequest?> watchRequest(String id) => Stream.multi((out) {
    void emit() => out.add(
      backend.booking == null
          ? null
          : DeliveryRequest.fromMap(backend.booking!),
    );
    emit();
    final subscription = backend.changes.stream.listen((_) => emit());
    out.onCancel = subscription.cancel;
  });
}

class _Places extends PlacesService {
  _Places(this.backend) : super(client: backend.client);
  final JasinSimulatorBackend backend;
  List<SelectedLocation> get points => [
    for (final p in backend.data['restaurants'])
      SelectedLocation(
        placeId: p['placeId'],
        name: p['name'],
        address: p['address'],
        latitude: (p['latitude'] as num).toDouble(),
        longitude: (p['longitude'] as num).toDouble(),
      ),
    const SelectedLocation(
      placeId: 'jasin-main-gate',
      name: 'UiTM Jasin main gate',
      address: 'Public campus entrance',
      latitude: 2.2213407,
      longitude: 102.4531015,
    ),
  ];
  @override
  Future<List<PlaceSuggestion>> autocomplete({
    required String input,
    required String sessionToken,
    required double latitude,
    required double longitude,
  }) async => points
      .where((p) => p.name.toLowerCase().contains(input.toLowerCase()))
      .map(
        (p) => PlaceSuggestion(
          placeId: p.placeId,
          name: p.name,
          address: p.address,
          distanceMeters: 100,
        ),
      )
      .toList();
  @override
  Future<SelectedLocation> getPlaceDetails(String id) async =>
      points.firstWhere((p) => p.placeId == id);
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final data = Map<String, dynamic>.from(
    jsonDecode(const String.fromEnvironment('KHIDMA_JASIN_FIXTURE')),
  );
  await Supabase.initialize(
    url: 'https://local-qa.invalid',
    publishableKey: 'synthetic-key',
    authOptions: const FlutterAuthClientOptions(
      autoRefreshToken: false,
      detectSessionInUri: false,
      localStorage: EmptyLocalStorage(),
    ),
    httpClient: MockClient((r) async => http.Response('[]', 200)),
  );
  final backend = JasinSimulatorBackend(data);
  await backend.signIn();
  final delivery = _Delivery(backend);
  runApp(
    MaterialApp(
      navigatorKey: appNavigatorKey,
      theme: KhidmaTheme.light(),
      builder: (context, child) => Stack(
        children: [
          child!,
          Positioned(
            right: 10,
            bottom: 32,
            child: Material(
              color: Colors.grey.shade200,
              borderRadius: BorderRadius.circular(20),
              child: Semantics(
                label: 'Local QA scenarios',
                button: true,
                child: IconButton(
                  icon: const Icon(Icons.science_outlined),
                  onPressed: () => showModalBottomSheet<void>(
                    context: appNavigatorKey.currentContext!,
                    builder: (context) => ListView(
                      shrinkWrap: true,
                      children: [
                        for (final name in [
                          'Seats: 1',
                          'Full and sold',
                          'Complete food request',
                          'Reset public results',
                          'Fail next booking',
                          'Radar offline',
                          'Radar online',
                          'Accept delivery',
                          'Complete delivery',
                        ])
                          ListTile(
                            title: Text(name),
                            onTap: () {
                              backend.scenario(name);
                              Navigator.pop(context);
                            },
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      home: Builder(
        builder: (context) => Scaffold(
          appBar: AppBar(title: const Text('UiTM Jasin local acceptance')),
          body: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const Text('Synthetic bookings only. No production connection.'),
              FilledButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => CampusRadarPage(
                      service: CampusService(
                        client: backend.client,
                        invalidations: backend.changes.stream,
                      ),
                    ),
                  ),
                ),
                child: const Text('Radar'),
              ),
              FilledButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => Scaffold(
                      appBar: AppBar(title: const Text('Delivery booking')),
                      body: SingleChildScrollView(
                        padding: const EdgeInsets.all(20),
                        child: DeliveryRequestPage(
                          deliveryService: delivery,
                          placesService: _Places(backend),
                          routesService: RoutesService(client: backend.client),
                        ),
                      ),
                    ),
                  ),
                ),
                child: const Text('Delivery'),
              ),
              StreamBuilder(
                stream: backend.changes.stream,
                builder: (context, _) => Text(
                  backend.booking == null
                      ? 'No local booking yet'
                      : 'Saved local booking\n${jsonEncode(backend.booking)}',
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
