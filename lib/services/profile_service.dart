import 'package:supabase_flutter/supabase_flutter.dart';

class ProfileInfo {
  const ProfileInfo({required this.name, required this.email});
  final String name;
  final String email;
}

class ProfileService {
  ProfileService({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  Future<ProfileInfo?> getProfile(String userId) async {
    try {
      final response = await _client
          .from('profiles')
          .select('name, email')
          .eq('id', userId)
          .single();
      return ProfileInfo(
        name: response['name'] as String? ?? 'Unknown',
        email: response['email'] as String? ?? '',
      );
    } catch (_) {
      return null;
    }
  }
}