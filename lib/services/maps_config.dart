abstract final class MapsConfig {
  static const placesApiKey =
      String.fromEnvironment('GOOGLE_PLACES_API_KEY');

  static const geocodingApiKey =
      String.fromEnvironment('GOOGLE_GEOCODING_API_KEY');

  static const iOSBundleId = 'com.akiff.Khidma';
}
