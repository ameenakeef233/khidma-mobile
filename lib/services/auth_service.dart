import 'campus_service.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

class AuthService {
  AuthService({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  Future<bool> register({
    required String name,
    required String email,
    required String password,
  }) async {
    final AuthResponse response;
    try {
      response = await _client.auth.signUp(
        email: email,
        password: password,
        data: {'name': name},
      );
    } on AuthException catch (error) {
      throw AuthServiceException(error.message);
    }

    final user = response.user;
    if (user == null) {
      throw const AuthServiceException(
        'Registration failed. Please try again.',
      );
    }

    // With email confirmation enabled, signUp returns no session. The profile
    // can only be written under the user's RLS identity after verification.
    if (response.session == null) return false;
    await _ensureProfile(name: name, email: email);
    return true;
  }

  Future<void> login({required String email, required String password}) async {
    try {
      await _client.auth.signInWithPassword(email: email, password: password);
      try {
        await _ensureProfile();
      } catch (_) {
        // A partial login must not leave a session that can skip LoginPage.
        await _client.auth.signOut();
        rethrow;
      }
    } on AuthException catch (error) {
      throw AuthServiceException(error.message);
    }
  }

  Future<void> _ensureProfile({String? name, String? email}) async {
    final user = _client.auth.currentUser;
    if (user == null) throw const AuthServiceException('Please sign in again.');
    try {
      final existing = await _client
          .from('profiles')
          .select('id')
          .eq('id', user.id)
          .maybeSingle();
      if (existing != null) return;
      final displayName =
          name ??
          user.userMetadata?['name'] as String? ??
          user.email?.split('@').first ??
          'User';
      await _client.from('profiles').insert({
        'id': user.id,
        'name': displayName,
        'email': email ?? user.email,
        'role': 1,
      });
    } on PostgrestException catch (error) {
      throw AuthServiceException(
        'Unable to load your profile: ${error.message}',
      );
    }
  }

  /// Returns 1 = user, 2 = driver, 3 = admin. Defaults to 1 if lookup fails.
  Future<void> deleteAccount() async {
    try {
      if (CampusService.enabled) {
        final owned = await _client
            .from('campus_circles')
            .select('id')
            .eq('owner_id', _client.auth.currentUser!.id)
            .limit(1);
        if (owned.isNotEmpty)
          throw const AuthServiceException(
            'Transfer ownership or delete your Circles in Community before deleting your account.',
          );
      }
      await _client.functions.invoke('delete-account');
      await _client.auth.signOut();
    } on FunctionException catch (error) {
      throw AuthServiceException(
        error.reasonPhrase ?? 'Unable to delete account.',
      );
    }
  }

  Future<int> getCurrentUserRole({bool strict = false}) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      if (strict) throw const AuthServiceException('Please sign in again.');
      return 1;
    }
    try {
      final response = await _client
          .from('profiles')
          .select('role')
          .eq('id', userId)
          .single();
      return response['role'] as int? ?? 1;
    } on PostgrestException {
      if (strict) rethrow;
      return 1;
    }
  }
}

class AuthServiceException implements Exception {
  const AuthServiceException(this.message);
  final String message;
}
