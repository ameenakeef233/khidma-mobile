import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:fyptest/services/auth_service.dart';

import 'carpool_service_test.dart' show clientFor;

void main() {
  for (final role in [1, 2]) {
    test('strict recovery restores role $role', () async {
      final client = await clientFor((request) async {
        expect(request.url.path, '/rest/v1/profiles');
        expect(request.url.queryParameters['id'], 'eq.qa-rider');
        return http.Response('{"role":$role}', 200,
            request: request,
            headers: {'content-type': 'application/json'});
      });
      addTearDown(client.dispose);
      expect(await AuthService(client: client).getCurrentUserRole(strict: true), role);
    });
  }

  test('strict recovery rejects failed role lookup rather than assuming student', () async {
    final client = await clientFor((request) async => http.Response(
        '{"message":"Unavailable","code":"PGRST000"}', 400,
        request: request,
        headers: {'content-type': 'application/json'}));
    addTearDown(client.dispose);
    final service = AuthService(client: client);
    await expectLater(service.getCurrentUserRole(strict: true),
        throwsA(isA<PostgrestException>()));
    expect(await service.getCurrentUserRole(), 1);
  });

  test('strict recovery rejects missing session', () async {
    final client = SupabaseClient('https://qa.invalid', 'test-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false));
    addTearDown(client.dispose);
    await expectLater(AuthService(client: client).getCurrentUserRole(strict: true),
        throwsA(isA<AuthServiceException>()));
  });
}
