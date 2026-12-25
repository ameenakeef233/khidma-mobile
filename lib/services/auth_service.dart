import 'campus_service.dart';
import 'quick_login_config.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

class AuthService {
  AuthService({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  bool get hasSession => _client.auth.currentSession != null;
  Stream<AuthState> get authEvents => _client.auth.onAuthStateChange;

  /// Expired access tokens are renewed using the persisted session. A temporary
  /// connection failure leaves that session available for the next retry.
  Future<bool> restoreSession() async {
    final session = await _client.auth.getSession();
    if (session == null) return false;
    await prepareSession();
    return true;
  }

  static String? googleEmail(User? user) {
    for (final identity in user?.identities ?? <UserIdentity>[]) {
      final data = identity.identityData;
      if (identity.provider == 'google' &&
          data?['email_verified'] == true &&
          data?['email'] is String) {
        return (data!['email'] as String).trim().toLowerCase();
      }
    }
    return null;
  }

  Future<void> prepareSession() async {
    try {
      await synchronizeGoogleEmail();
    } on GoogleEmailSyncException {
      // Email reconciliation is optional after successful authentication. Keep
      // the valid session; Account & notifications exposes the retry action.
    }
    await _ensureProfile();
  }

  Future<void> synchronizeGoogleEmail() async {
    final user = _client.auth.currentUser;
    final linkedEmail = googleEmail(user);
    if (linkedEmail == null) return;
    if (user!.email == linkedEmail &&
        user.emailConfirmedAt != null &&
        user.newEmail?.isNotEmpty != true) {
      await QuickLoginConfig.rememberEmail(user.id, linkedEmail);
      return;
    }
    try {
      final response = await _client.functions.invoke(
        'sync-google-email',
        body: const <String, dynamic>{},
      );
      final data = Map<String, dynamic>.from(response.data as Map);
      if (_client.auth.currentUser?.id != user.id) {
        throw const AuthServiceException(
          'Your account changed. Please sign in again.',
        );
      }
      final email = data['email'];
      if (data['linked'] != true || email is! String) {
        throw const GoogleEmailSyncException(
          'Couldn’t update your Google email. Please try again.',
        );
      }
      if (data['changed'] == true ||
          user.email != email ||
          user.newEmail?.isNotEmpty == true) {
        final refreshed = (await _client.auth.refreshSession()).user;
        if (refreshed != null && refreshed.id != user.id) {
          throw const AuthServiceException(
            'Your account changed. Please sign in again.',
          );
        }
        if (refreshed?.id != user.id || refreshed?.email != email) {
          throw const GoogleEmailSyncException(
            'Couldn’t refresh your account email. Please try again.',
          );
        }
      }
      await QuickLoginConfig.rememberEmail(user.id, email);
    } on FunctionException catch (error) {
      final details = error.details;
      throw GoogleEmailSyncException(
        error.status == 409 && details is Map && details['error'] is String
            ? details['error'] as String
            : 'Google is linked, but your account email could not be updated. Please try again.',
      );
    } on AuthException {
      throw const GoogleEmailSyncException(
        'Couldn’t refresh your account email. Please try again.',
      );
    } on AuthServiceException {
      rethrow;
    } catch (_) {
      throw const GoogleEmailSyncException(
        'Google is linked, but your account email could not be updated. Please try again.',
      );
    }
  }

  Future<void> endSession() => _client.auth.signOut();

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
        await prepareSession();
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
          user.userMetadata?['full_name'] as String? ??
          user.email?.split('@').first ??
          'User';
      await _client.from('profiles').insert({
        'id': user.id,
        'name': displayName,
        'email': email ?? user.email,
        'role': 1,
        if (user.userMetadata?['avatar_url'] is String)
          'avatar_url': user.userMetadata!['avatar_url'],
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

class GoogleEmailSyncException extends AuthServiceException {
  const GoogleEmailSyncException(super.message);
}
