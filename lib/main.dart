import 'services/theme_service.dart';
import 'services/session_storage.dart';

import 'dart:convert';

import 'package:flutter/material.dart';

import 'widgets/keyboard_dismiss.dart';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

// import 'package:google_fonts/google_fonts.dart';
import 'pages/loginpage.dart';
import 'pages/session_bootstrap_page.dart';
import 'widgets/khidma_theme.dart';
import 'widgets/app_overlay.dart';
import 'widgets/app_mode_host.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Supabase.initialize(
    url: 'https://hxrhegbxpigijevoxydj.supabase.co',
    publishableKey: 'sb_publishable_scp8Gx-6hZ6TtGwRd-Otww_pC1z7EKw',
    authOptions: FlutterAuthClientOptions(
      autoRefreshToken: true,
      persistSession: true,
      localStorage: SessionStorage(
        SharedPreferencesLocalStorage(
          persistSessionKey: 'sb-hxrhegbxpigijevoxydj-auth-token',
        ),
      ),
    ),
  );
  // #region agent log
  khidmaAgentLog(
    location: 'main.dart:afterSupabase',
    message: 'supabase_init_completed',
    hypothesisId: 'H3',
    data: const {'stage': 'before_runApp'},
  );
  // #endregion

  try {
    await ThemeService.instance.load();
  } catch (_) {
    // Storage availability must not prevent opening the app; use System mode.
  }
  runApp(const KhidmaApp());
}

// #region agent log
void khidmaAgentLog({
  required String location,
  required String message,
  required String hypothesisId,
  Map<String, Object?> data = const {},
}) {
  if (!kDebugMode || !const bool.fromEnvironment('KHIDMA_DEBUG_LOGGING'))
    return;
  http
      .post(
        Uri.parse(
          'http://127.0.0.1:7770/ingest/788b1a77-4d28-46d5-9ac5-bc61089d3b3c',
        ),
        headers: {
          'Content-Type': 'application/json',
          'X-Debug-Session-Id': '99f238',
        },
        body: jsonEncode({
          'sessionId': '99f238',
          'timestamp': DateTime.now().millisecondsSinceEpoch,
          'location': location,
          'message': message,
          'hypothesisId': hypothesisId,
          'data': data,
        }),
      )
      .then((_) {}, onError: (_) {});
}
// #endregion

class KhidmaApp extends StatelessWidget {
  const KhidmaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ThemeService.instance,
      builder: (context, _) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'KHIDMA',
        theme: KhidmaTheme.light(),
        darkTheme: KhidmaTheme.dark(),
        themeMode: ThemeService.instance.mode,
        home: Supabase.instance.client.auth.currentSession != null
            ? const SessionBootstrapPage()
            : const LoginPage(),
        navigatorKey: appNavigatorKey,
        builder: (context, child) => KeyboardDismiss(
          child: AppModeHost(child: child ?? const SizedBox.shrink()),
        ),
      ),
    );
  }
}
