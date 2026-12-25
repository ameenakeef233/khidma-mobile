import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:fyptest/models/selected_location.dart';
import 'package:fyptest/services/job_navigation_service.dart';
import 'package:fyptest/services/places_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _Places extends PlacesService {
  _Places(SupabaseClient client) : super(client: client);

  final locations = <String, SelectedLocation>{};
  final requestedDetails = <String>[];
  String? searchedName;
  double? searchedLat, searchedLng;
  int searches = 0;
  bool fail = false;
  Completer<List<PlaceSuggestion>>? pending;

  @override
  Future<List<PlaceSuggestion>> autocomplete({
    required String input,
    required String sessionToken,
    required double latitude,
    required double longitude,
  }) async {
    searches++;
    searchedName = input;
    searchedLat = latitude;
    searchedLng = longitude;
    if (fail) throw const PlacesException('Offline');
    if (pending != null) return pending!.future;
    return locations.values
        .map(
          (place) => PlaceSuggestion(
            placeId: place.placeId,
            name: place.name,
            address: place.address,
            distanceMeters: null,
          ),
        )
        .toList();
  }

  @override
  Future<SelectedLocation> getPlaceDetails(String placeId) async {
    requestedDetails.add(placeId);
    return locations[placeId]!;
  }
}

SelectedLocation place(String id, double lat, double lng) => SelectedLocation(
  placeId: id,
  name: 'Library',
  address: 'Campus',
  latitude: lat,
  longitude: lng,
);

void main() {
  late SupabaseClient client;
  late _Places places;
  late JobNavigationService navigation;

  setUp(() {
    client = SupabaseClient(
      'https://qa.invalid',
      'test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    places = _Places(client);
    navigation = JobNavigationService(places: places);
  });
  tearDown(() => client.dispose());

  Future<Uri> open({double lat = 2.25, String label = 'Library'}) =>
      navigation.googleMaps(lat: lat, lng: 102.48, label: label);

  test(
    'Google gets the exact named place and current-location navigation',
    () async {
      places.locations.addAll({
        'wrong-branch': place('wrong-branch', 2.29, 102.51),
        'correct-place': place('correct-place', 2.25, 102.48),
      });
      final uri = await open();
      expect(uri.scheme, 'https');
      expect(uri.host, 'www.google.com');
      expect(uri.path, '/maps/dir/');
      expect(uri.queryParameters, {
        'api': '1',
        'destination': '2.25,102.48',
        'destination_place_id': 'correct-place',
        'travelmode': 'driving',
        'dir_action': 'navigate',
      });
      expect(places.searchedName, 'Library');
      expect(places.searchedLat, 2.25);
      expect(places.searchedLng, 102.48);
    },
  );

  test('a nearby place cannot replace a manually chosen pin', () async {
    places.locations['nearby'] = place('nearby', 2.2501, 102.48);
    final uri = await open();
    expect(uri.queryParameters['destination'], '2.25,102.48');
    expect(uri.queryParameters, isNot(contains('destination_place_id')));
  });

  test(
    'minor numeric precision differences still recognize the same place',
    () async {
      places.locations['precise'] = place('precise', 2.25000001, 102.48000001);
      expect((await open()).queryParameters['destination_place_id'], 'precise');
      expect((await open()).queryParameters['destination'], '2.25,102.48');
    },
  );

  test(
    'unavailable search and missing matches preserve the route endpoint',
    () async {
      for (final fail in [false, true]) {
        places.fail = fail;
        final uri = await open();
        expect(uri.queryParameters['destination'], '2.25,102.48');
        expect(uri.queryParameters['dir_action'], 'navigate');
        expect(uri.queryParameters, isNot(contains('destination_place_id')));
      }
    },
  );

  testWidgets(
    'a slow lookup falls back after three seconds and ignores late matches',
    (tester) async {
      places.pending = Completer<List<PlaceSuggestion>>();
      Uri? result;
      open().then((uri) => result = uri);
      await tester.pump(const Duration(milliseconds: 2999));
      expect(result, isNull);
      await tester.pump(const Duration(milliseconds: 1));
      expect(result!.queryParameters['destination'], '2.25,102.48');
      expect(result!.queryParameters, isNot(contains('destination_place_id')));
      places.pending!.complete([]);
      await tester.pump();
      expect(result!.queryParameters['destination'], '2.25,102.48');
    },
  );

  test(
    'recognized points are reused but another stop is resolved separately',
    () async {
      places.locations['exact'] = place('exact', 2.25, 102.48);
      await open();
      await open();
      expect(places.searches, 1);
      await open(lat: 2.26);
      expect(places.searches, 2);
      expect(
        (await open(lat: 2.26)).queryParameters,
        isNot(contains('destination_place_id')),
      );
    },
  );

  test(
    'failed lookups can be retried and search requests stay bounded',
    () async {
      places.fail = true;
      await open();
      places.fail = false;
      for (var i = 0; i < 6; i++) {
        places.locations['place-$i'] = place('place-$i', 3, 103);
      }
      await open();
      expect(places.searches, 2);
      expect(places.requestedDetails, hasLength(3));
    },
  );

  test(
    'special characters are encoded without changing destination parameters',
    () async {
      places.locations['id&with=characters'] = place(
        'id&with=characters',
        2.25,
        102.48,
      );
      final uri = await open(label: 'Café A&B / Gate #2');
      expect(places.searchedName, 'Café A&B / Gate #2');
      expect(uri.queryParameters['destination_place_id'], 'id&with=characters');
      expect(Uri.parse(uri.toString()).queryParameters, uri.queryParameters);
      expect(uri.queryParameters['destination'], '2.25,102.48');
    },
  );
}
