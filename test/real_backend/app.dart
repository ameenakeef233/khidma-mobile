// Actual KHIDMA app and actual services, backed by the disposable PostgreSQL DB.
// No MockClient, prebuilt markers, synthetic HTTP responses, or prod writes.
import 'package:flutter/material.dart';
import 'package:fyptest/main.dart' show KhidmaApp;
import 'package:fyptest/pages/campus_radar_page.dart';
import 'package:fyptest/pages/explore_page.dart';
import 'package:fyptest/widgets/app_overlay.dart' show appNavigatorKey;

import 'local_session.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeLocalBackend();
  runApp(
    const Directionality(
      textDirection: TextDirection.ltr,
      child: Banner(
        message: 'LOCAL DB',
        location: BannerLocation.topStart,
        child: KhidmaApp(),
      ),
    ),
  );
  WidgetsBinding.instance.addPostFrameCallback((_) {
    appNavigatorKey.currentState?.push(
      MaterialPageRoute<void>(
        builder: (_) =>
            const String.fromEnvironment('KHIDMA_QA_SCREEN') == 'explore'
            ? const ExplorePage()
            : const CampusRadarPage(),
      ),
    );
  });
}
