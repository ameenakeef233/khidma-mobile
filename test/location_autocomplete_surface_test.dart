import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fyptest/services/places_service.dart';
import 'package:fyptest/widgets/location_autocomplete_field.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _FakePlacesService extends PlacesService {
  _FakePlacesService()
    : super(
        client: SupabaseClient(
          'https://qa.invalid',
          'test-key',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        ),
      );

  @override
  Future<List<PlaceSuggestion>> autocomplete({
    required String input,
    required String sessionToken,
    required double latitude,
    required double longitude,
  }) async => const [
    PlaceSuggestion(
      placeId: 'qa-place',
      name: 'QA Campus',
      address: 'QA Campus, Segamat',
      distanceMeters: 100,
    ),
  ];
}

void main() {
  testWidgets('location suggestions paint above their card surface', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LocationAutocompleteField(
            label: 'Destination',
            icon: Icons.place_outlined,
            currentLatitude: 2.5,
            currentLongitude: 102.8,
            placesService: _FakePlacesService(),
            onSelected: (_) {},
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), 'QA');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.byType(ListTile), findsOneWidget);
    expect(find.text('QA Campus'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
