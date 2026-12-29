import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_service.dart';
import 'campus_service.dart';

class ProfileInfo {
  const ProfileInfo({required this.name, required this.email, this.avatarUrl});
  final String name;
  final String email;
  final String? avatarUrl;
}

class ProfileService {
  ProfileService({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  Stream<ProfileInfo?> watchCurrentProfile() =>
      CampusService(client: _client).watch(() async {
        final id = _client.auth.currentUser?.id;
        return id == null ? null : await getProfile(id);
      });

  Future<ProfileUpdate> updateDetails({
    required String name,
    required String email,
  }) async {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw const ProfileUpdateException('Please sign in again.');
    }
    final displayName = name.trim(), requested = email.trim().toLowerCase();
    if (displayName.isEmpty || displayName.length > 80) {
      throw const ProfileUpdateException(
        'Enter a name between 1 and 80 characters.',
      );
    }
    if (requested.length > 254 ||
        !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(requested)) {
      throw const ProfileUpdateException('Enter a valid email address.');
    }
    var emailRequested = false;
    var current = user;
    try {
      final verified = (await _client.auth.getUser()).user;
      if (verified == null ||
          verified.id != user.id ||
          _client.auth.currentUser?.id != user.id) {
        throw const ProfileUpdateException(
          'Your account changed. Reopen your profile.',
        );
      }
      current = verified;
      final googleEmail = AuthService.googleEmail(current);
      if (googleEmail != null && requested != googleEmail) {
        throw const ProfileUpdateException(
          'Your email is managed by your linked Google account.',
        );
      }
      if (googleEmail != null &&
          (current.email != googleEmail ||
              current.newEmail?.isNotEmpty == true)) {
        throw const ProfileUpdateException(
          'Your Google email is being updated. Reopen your profile and try again.',
        );
      }
      if (requested != (current.email ?? '').toLowerCase() &&
          requested != (current.newEmail ?? '').toLowerCase()) {
        current =
            (await _client.auth.updateUser(UserAttributes(email: requested)))
                .user ??
            current;
        emailRequested = true;
      }
      final saved = await _client
          .from('profiles')
          .update({'name': displayName})
          .eq('id', user.id)
          .select('id')
          .maybeSingle();
      if (saved == null) {
        throw const PostgrestException(message: 'Profile unavailable.');
      }
    } on AuthException catch (error) {
      throw ProfileUpdateException(error.message);
    } on PostgrestException {
      throw ProfileUpdateException(
        emailRequested
            ? 'Your email change was requested, but your name could not be saved. Retry to finish saving.'
            : 'Your name could not be saved. Please try again.',
      );
    }
    return ProfileUpdate(
      name: displayName,
      email: current.email ?? user.email ?? requested,
      pendingEmail: current.newEmail?.isNotEmpty == true
          ? current.newEmail
          : null,
    );
  }

  Future<ProfileInfo?> getProfile(String userId) async {
    try {
      final ownsProfile = _client.auth.currentUser?.id == userId;
      final response = await _client
          .from(ownsProfile ? 'profiles' : 'profile_directory')
          .select(ownsProfile ? 'name, email, avatar_url' : 'name, avatar_url')
          .eq('id', userId)
          .single();
      return ProfileInfo(
        name: response['name'] as String? ?? 'Unknown',
        email: response['email'] as String? ?? '',
        avatarUrl: response['avatar_url'] as String?,
      );
    } catch (_) {
      return null;
    }
  }
}

class ProfileUpdate {
  const ProfileUpdate({
    required this.name,
    required this.email,
    this.pendingEmail,
  });
  final String name, email;
  final String? pendingEmail;
}

class ProfileUpdateException implements Exception {
  const ProfileUpdateException(this.message);
  final String message;
}
