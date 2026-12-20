import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';

const localApiUrl = String.fromEnvironment('KHIDMA_LOCAL_API_URL');
Map<String, dynamic> get localTokens => Map<String, dynamic>.from(
  jsonDecode(const String.fromEnvironment('KHIDMA_LOCAL_QA_TOKENS')),
);
Future<void> signInLocalAccount(SupabaseClient client, String account) async {
  if (!localApiUrl.startsWith('http://127.0.0.1:')) {
    throw StateError('Local backend required.');
  }
  final id = '00000000-0000-0000-0000-${account.padLeft(12, '0')}';
  await client.auth.recoverSession(
    jsonEncode({
      'access_token': localTokens[account],
      'refresh_token': 'local-test-only',
      'token_type': 'bearer',
      'expires_in': 86400,
      'user': {
        'id': id,
        'email': 'radar-local-$account@example.invalid',
        'app_metadata': {},
        'user_metadata': {},
        'aud': 'authenticated',
        'created_at': '2026-01-01T00:00:00Z',
      },
    }),
  );
}

Future<SupabaseClient> localClient(String account) async {
  final client = SupabaseClient(
    localApiUrl,
    'local-test-only',
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );
  await signInLocalAccount(client, account);
  return client;
}

Future<void> initializeLocalBackend() async {
  if (!localApiUrl.startsWith('http://127.0.0.1:')) {
    throw StateError('Local backend required.');
  }
  await Supabase.initialize(
    url: localApiUrl,
    publishableKey: 'local-test-only',
    authOptions: const FlutterAuthClientOptions(
      autoRefreshToken: false,
      detectSessionInUri: false,
      localStorage: EmptyLocalStorage(),
    ),
  );
  await signInLocalAccount(Supabase.instance.client, '1');
}
