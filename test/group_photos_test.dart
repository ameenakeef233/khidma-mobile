import 'dart:io';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:fyptest/pages/create_group_page.dart';
import 'package:fyptest/services/campus_service.dart';
import 'package:fyptest/widgets/khidma_theme.dart';

import 'carpool_service_test.dart' show clientFor;
import 'group_activity_polish_test.dart' show GroupFixture;

class PhotoGroupFixture extends GroupFixture {
  int uploads = 0;
  String? savedPhoto;
  bool failUpload = false;
  @override
  Future<String> uploadGroupPhoto({
    required File file,
    required String groupId,
    required String clientId,
  }) async {
    uploads++;
    if (failUpload)
      throw const GroupException(
        'Couldn’t upload the group photo. Try again or choose another photo.',
      );
    return 'campus-group:owner/$groupId/$clientId.png';
  }

  @override
  Future<void> saveGroup({
    required String id,
    required String name,
    required String description,
    required List<String> members,
    required bool create,
    String? imageUrl,
  }) async {
    savedPhoto = imageUrl;
    await super.saveGroup(
      id: id,
      name: name,
      description: description,
      members: members,
      create: create,
      imageUrl: imageUrl,
    );
  }
}

void main() {
  late File photo;
  setUp(() async {
    final directory = await Directory.systemTemp.createTemp(
      'khidma-group-photo-fixture-',
    );
    addTearDown(() => directory.delete(recursive: true));
    photo = await File('${directory.path}/photo.png').writeAsBytes(
      base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAQAAAAECAYAAACp8Z5+AAAAEklEQVR4nGPoctX9j4wZSBcAACuoH7EMJq/3AAAAAElFTkSuQmCC',
      ),
    );
  });
  test(
    'photo creation uses one atomic RPC and no invitation request',
    () async {
      final calls = <http.Request>[];
      final client = await clientFor((request) async {
        calls.add(request);
        return http.Response(
          '"group"',
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      });
      addTearDown(client.dispose);
      await CampusService(client: client).saveGroup(
        id: 'group',
        name: 'Study group',
        description: 'Library',
        members: ['friend'],
        create: true,
        imageUrl: 'campus-group:owner/group/photo.png',
      );
      expect(calls, hasLength(1));
      expect(
        calls.single.url.path,
        '/rest/v1/rpc/campus_save_group_with_photo',
      );
      expect(jsonDecode(calls.single.body), {
        'p_id': 'group',
        'p_name': 'Study group',
        'p_description': 'Library',
        'p_members': ['friend'],
        'p_image_url': 'campus-group:owner/group/photo.png',
      });
    },
  );

  test('groups without a photo preserve the existing create and add-member contract', () async {
    final requests = <http.Request>[];
    final client = await clientFor((r) async {
      requests.add(r);
      return http.Response(
        '"group"',
        200,
        request: r,
        headers: {'content-type': 'application/json'},
      );
    });
    addTearDown(client.dispose);
    final service = CampusService(client: client);
    for (final create in [true, false]) {
      await service.saveGroup(
        id: 'group',
        name: 'Study',
        description: '',
        members: ['friend'],
        create: create,
      );
    }
    expect(
      requests.every((r) => r.url.path.endsWith('/campus_save_group')),
      isTrue,
    );
    expect(jsonDecode(requests[0].body)['p_create'], isTrue);
    expect(jsonDecode(requests[1].body)['p_create'], isFalse);
  });

  test('friend validation errors explain the actual cause without claiming a network failure', () async {
    final client = await clientFor(
      (r) async => http.Response(
        '{"message":"Only friends who follow you back can be added.","code":"P0001"}',
        400,
        request: r,
        headers: {'content-type': 'application/json'},
      ),
    );
    addTearDown(client.dispose);
    await expectLater(
      CampusService(client: client).saveGroup(
        id: 'group',
        name: 'Study',
        description: '',
        members: ['friend'],
        create: true,
      ),
      throwsA(
        isA<GroupException>().having(
          (e) => e.message,
          'message',
          allOf(contains('no longer follows'), isNot(contains('connection'))),
        ),
      ),
    );
  });

  test('group photos use owner-scoped private uploads and cached signed URLs', () async {
    final calls = <http.Request>[];
    final client = await clientFor((request) async {
      calls.add(request);
      final body = request.url.path.contains('/object/sign/')
          ? '{"signedURL":"/object/sign/campus-group-avatars/qa-rider/group/photo.png?token=test"}'
          : '{"Key":"campus-group-avatars/qa-rider/group/photo.png","Id":"photo"}';
      return http.Response(
        body,
        200,
        request: request,
        headers: {'content-type': 'application/json'},
      );
    });
    addTearDown(client.dispose);
    final service = CampusService(client: client);
    final reference = await service.uploadGroupPhoto(
      file: photo,
      groupId: 'group',
      clientId: 'photo',
    );
    expect(reference, 'campus-group:qa-rider/group/photo.png');
    expect(calls.single.method, 'POST');
    expect(
      calls.single.url.path,
      '/storage/v1/object/campus-group-avatars/qa-rider/group/photo.png',
    );
    final first = await service.groupPhotoUrl(reference);
    expect(first, contains('/object/sign/'));
    expect(await service.groupPhotoUrl(reference), first);
    expect(calls, hasLength(2));
    expect(calls.any((r) => r.url.path.contains('/object/public/')), isFalse);
  });

  test('oversized and disguised files fail before upload', () async {
    var requests = 0;
    final client = await clientFor((r) async {
      requests++;
      throw StateError('No network expected');
    });
    addTearDown(client.dispose);
    final directory = await Directory.systemTemp.createTemp(
      'khidma-group-photo-test-',
    );
    addTearDown(() => directory.delete(recursive: true));
    final large = await File('${directory.path}/large.png')
        .writeAsBytes(List.filled(5 * 1024 * 1024 + 1, 0));
    final invalid = await File('${directory.path}/disguised.png')
        .writeAsString('not an image');
    final service = CampusService(client: client);
    for (final file in [large, invalid]) {
      await expectLater(
        service.uploadGroupPhoto(
          file: file,
          groupId: 'group',
          clientId: 'photo',
        ),
        throwsA(isA<GroupException>()),
      );
    }
    expect(requests, 0);
  });

  Future<void> mount(WidgetTester tester, PhotoGroupFixture service) async {
    addTearDown(service.changes.close);
    await tester.pumpWidget(
      MaterialApp(
        theme: KhidmaTheme.light(),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => CreateGroupPage(
                    service: service,
                    photoPicker: (_) async => photo,
                  ),
                ),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add photo (optional)'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Study group');
    tester.testTextInput.hide();
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
  }

  testWidgets(
    'creating with a photo uploads once and preserves the chosen photo on a retry',
    (tester) async {
      final service = PhotoGroupFixture()..fail = true;
      await mount(tester, service);
      await tester.tap(find.byKey(const ValueKey('save-group')));
      await tester.pumpAndSettle();
      expect(service.uploads, 1);
      expect(service.savedPhoto, startsWith('campus-group:'));
      expect(find.text('Study group'), findsOneWidget);
      expect(find.text('Change photo'), findsOneWidget);
      final id = service.saved.single.id;
      service.fail = false;
      await tester.tap(find.byKey(const ValueKey('save-group')));
      await tester.pumpAndSettle();
      expect(service.uploads, 1);
      expect(service.saved.last.id, id);
      expect(find.text('Open'), findsOneWidget);
    },
  );

  testWidgets(
    'photo upload failure keeps the draft and does not partially create a group',
    (tester) async {
      final service = PhotoGroupFixture()..failUpload = true;
      await mount(tester, service);
      await tester.tap(find.byKey(const ValueKey('save-group')));
      await tester.pumpAndSettle();
      expect(service.saved, isEmpty);
      expect(find.text('Study group'), findsOneWidget);
      expect(find.text('Change photo'), findsOneWidget);
    },
  );
}
