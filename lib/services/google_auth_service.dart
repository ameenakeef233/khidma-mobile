import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_service.dart';

class GoogleAuthService {
  GoogleAuthService({SupabaseClient? client})
    : client = client ?? Supabase.instance.client;
  final SupabaseClient client;
  static const callback = 'khidma://auth/callback';

  String? get linkedEmail => AuthService.googleEmail(client.auth.currentUser);

  Future<void> start({bool link = false}) async {
    if (link && client.auth.currentUser == null) {
      throw const AuthServiceException('Sign in before linking Google.');
    }
    try {
      final config = await client.rpc('khidma_auth_features') as Map;
      if (config['google_ready'] != true) {
        throw const AuthServiceException(
          'Google sign-in is being set up. You can still sign in with your email and password.',
        );
      }
      final launched = link
          ? await client.auth.linkIdentity(
              OAuthProvider.google,
              redirectTo: callback,
              authScreenLaunchMode: LaunchMode.externalApplication,
              queryParams: {'prompt': 'select_account'},
            )
          : await client.auth.signInWithOAuth(
              OAuthProvider.google,
              redirectTo: callback,
              authScreenLaunchMode: LaunchMode.externalApplication,
              queryParams: {'prompt': 'select_account'},
            );
      if (!launched) {
        throw const AuthServiceException(
          'Couldn’t open Google. Please try again.',
        );
      }
    } on AuthException catch (error) {
      final conflict = {
        'identity_already_exists',
        'identity_already_linked',
        'email_exists',
      }.contains(error.code);
      throw AuthServiceException(
        conflict
            ? 'That Google account is already linked to an account. Sign in to that account instead.'
            : 'Couldn’t connect Google. Please try again.',
      );
    } on PostgrestException {
      throw const AuthServiceException(
        'Google sign-in is unavailable right now. Please try again.',
      );
    }
  }
}
