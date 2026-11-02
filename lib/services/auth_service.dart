import 'package:supabase_flutter/supabase_flutter.dart';

class AuthService {
  AuthService({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  Future<void> register({
    required String name,
    required String email,
    required String password,
    required int role,
  }) async {
    final AuthResponse response;
    try {
      response = await _client.auth.signUp(email: email, password: password);
    } on AuthException catch (error) {
      throw AuthServiceException(error.message);
    }

    final user = response.user;
    if (user == null) {
      throw const AuthServiceException('Pendaftaran gagal, sila cuba lagi.');
    }

    try {
      await _client.from('profiles').insert({
        'id': user.id,
        'name': name,
        'email': email,
        'role': role,
      });
    } on PostgrestException catch (error) {
      throw AuthServiceException(
        'Akaun dicipta tapi profil gagal disimpan: ${error.message}',
      );
    }
  }

  Future<void> login({required String email, required String password}) async {
    try {
      await _client.auth.signInWithPassword(email: email, password: password);
    } on AuthException catch (error) {
      throw AuthServiceException(error.message);
    }
  }

  /// Returns 1 = user, 2 = driver, 3 = admin. Defaults to 1 if lookup fails.
  Future<void> deleteAccount() async {
    try {
      await _client.functions.invoke('delete-account');
    } on FunctionException catch (error) {
      throw AuthServiceException(error.reasonPhrase ?? 'Gagal padam akaun.');
    }
  }

  Future<int> getCurrentUserRole() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return 1;
    try {
      final response = await _client
          .from('profiles')
          .select('role')
          .eq('id', userId)
          .single();
      return response['role'] as int? ?? 1;
    } on PostgrestException {
      return 1;
    }
  }
}

class AuthServiceException implements Exception {
  const AuthServiceException(this.message);
  final String message;
}
