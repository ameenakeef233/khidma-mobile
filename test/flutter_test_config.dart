import 'dart:async';
import 'dart:io';

// ignore: depend_on_referenced_packages
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart';

import 'support/fake_google_maps.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  if (!Platform.isIOS && !Platform.isAndroid) {
    GoogleMapsFlutterPlatform.instance = FakeGoogleMaps();
  }
  await testMain();
}
