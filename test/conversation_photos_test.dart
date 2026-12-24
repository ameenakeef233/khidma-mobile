import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:fyptest/models/service_chat_context.dart';
import 'package:fyptest/pages/community_page.dart';
import 'package:fyptest/services/campus_service.dart';
import 'package:fyptest/widgets/khidma_theme.dart';

import 'carpool_service_test.dart' show clientFor;
import 'person_chat_contexts_test.dart' show PersonChatFixture, booking;

class PhotoFixture extends PersonChatFixture {
  int uploads = 0;
  final photos =
      <
        ({
          String id,
          String body,
          String? peer,
          String? circle,
          ServiceChatContext? context,
          String image,
        })
      >[];
  @override
  Future<String> uploadConversationPhoto({
    required File file,
    required String clientId,
    String? peerId,
    String? circleId,
    ServiceChatContext? context,
  }) async {
    uploads++;
    return '${CampusService.chatPhotoPrefix}direct/me/akif/$clientId.jpg';
  }

  @override
  Future<void> sendConversationPhoto({
    required String imageUrl,
    required String body,
    required String clientId,
    String? peerId,
    String? circleId,
    ServiceChatContext? context,
  }) async {
    photos.add((
      id: clientId,
      body: body,
      peer: peerId,
      circle: circleId,
      context: context,
      image: imageUrl,
    ));
    if (failNext) {
      failNext = false;
      throw StateError('offline');
    }
    changes.add(null);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late File file;
  setUp(() async {
    final dir = await Directory.systemTemp.createTemp('khidma-chat-photo-');
    addTearDown(() => dir.delete(recursive: true));
    file = await File('${dir.path}/photo.png').writeAsBytes(
      base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jM1sAAAAASUVORK5CYII=',
      ),
    );
  });

  Future<void> mount(
    WidgetTester tester,
    PhotoFixture service, {
    String? circleId,
    ServiceChatContext? context,
    bool cancelPicker = false,
  }) async {
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await service.changes.close();
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: KhidmaTheme.light(),
        home: CampusConversationPage(
          peerId: circleId == null ? 'akif' : null,
          circleId: circleId,
          title: 'Chat',
          service: service,
          initialContext: context,
          photoPicker: () async => cancelPicker ? null : XFile(file.path),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> pick(WidgetTester tester) async {
    // Native file reads and image decoding must run outside the test's fake
    // async clock, just as the real platform picker does on the phone.
    await tester.runAsync(() async {
      await tester.tap(find.byTooltip('Send photo'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();
  }

  for (final kind in [
    'direct',
    'group',
    'transport',
    'carpool',
    'delivery',
    'marketplace',
  ]) {
    testWidgets(
      '$kind chat always has photos with preview and optional caption',
      (tester) async {
        final service = PhotoFixture();
        final context = ['direct', 'group'].contains(kind)
            ? null
            : ServiceChatContext(
                kind: kind,
                id: booking.id,
                targetId: booking.targetId,
                title: 'Service',
                peerId: 'akif',
              );
        await mount(
          tester,
          service,
          circleId: kind == 'group' ? 'group' : null,
          context: context,
        );
        expect(find.byTooltip('Send photo'), findsOneWidget);
        await pick(tester);
        expect(find.textContaining('Photo ready'), findsOneWidget);
        expect(service.uploads, 0);
        await tester.enterText(find.byType(TextField), 'Here is the photo');
        await tester.tap(find.byTooltip('Send message'));
        await tester.pumpAndSettle();
        expect(service.uploads, 1);
        expect(service.photos.single.body, 'Here is the photo');
        expect(service.photos.single.context?.kind, context?.kind);
        expect(service.photos.single.circle, kind == 'group' ? 'group' : null);
        expect(service.photos.single.peer, kind == 'group' ? null : 'akif');
        expect(find.textContaining('Photo ready'), findsNothing);
        expect(find.byType(Dialog), findsNothing);
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller!.text,
          isEmpty,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'failed send keeps the photo, caption and retry ID without another upload',
    (tester) async {
      final service = PhotoFixture()..failNext = true;
      await mount(tester, service);
      await pick(tester);
      await tester.enterText(find.byType(TextField), 'Keep this caption');
      await tester.tap(find.byTooltip('Send message'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Photo ready'), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Keep this caption',
      );
      expect(find.byType(Dialog), findsNothing);
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(service.uploads, 1);
      expect(service.photos[0].id, service.photos[1].id);
      expect(service.photos[0].image, service.photos[1].image);
      expect(find.textContaining('Photo ready'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('canceling the picker leaves the draft and composer usable', (
    tester,
  ) async {
    final service = PhotoFixture();
    await mount(tester, service, cancelPicker: true);
    await tester.enterText(find.byType(TextField), 'Draft');
    await pick(tester);
    expect(service.uploads, 0);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'Draft',
    );
    expect(
      tester
          .widget<IconButton>(
            find.widgetWithIcon(IconButton, Icons.photo_outlined),
          )
          .onPressed,
      isNotNull,
    );
    expect(find.byType(Dialog), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'consecutive messages about one service share a single highlight',
    (tester) async {
      final service = PhotoFixture();
      for (var i = 0; i < 2; i++) {
        service.history.add({
          'id': '$i',
          'body': 'Update $i',
          'sender_id': 'akif',
          'created_at': '2026-12-23T10:00:00Z',
          'service_kind': booking.kind,
          'service_id': booking.id,
          'service_title': booking.title,
          'service_target_id': booking.targetId,
        });
      }
      await mount(tester, service);
      expect(find.text('Private ride · Booking'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'My draft');
      service.changes.add(null);
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'My draft',
      );
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'ordinary and group photo sends use the participant-checked RPC',
    () async {
      final calls = <http.Request>[];
      final client = await clientFor((r) async {
        calls.add(r);
        return http.Response(
          '"message"',
          200,
          request: r,
          headers: {'content-type': 'application/json'},
        );
      });
      addTearDown(client.dispose);
      final service = CampusService(client: client);
      for (final circle in [null, 'circle']) {
        await service.sendConversationPhoto(
          peerId: circle == null ? 'akif' : null,
          circleId: circle,
          imageUrl: '${CampusService.chatPhotoPrefix}photo/path.jpg',
          body: '',
          clientId: 'request',
        );
        expect(calls.last.url.path, '/rest/v1/rpc/campus_send_chat_photo');
        final body = jsonDecode(calls.last.body);
        expect(body['p_circle'], circle);
        expect(body['p_image_path'], 'photo/path.jpg');
      }
    },
  );

  test('private chat photo URLs are resolved and cached without blocking other messages', () async {
    var signed = 0;
    var unavailable = false;
    final client = await clientFor((r) async {
      if (r.url.path.contains('/rpc/')) {
        return http.Response(
          jsonEncode([
            {'id': 'normal', 'body': 'Hello'},
            {
              'id': 'photo',
              'body': '',
              'image_url':
                  '${CampusService.chatPhotoPrefix}direct/sender/peer/photo.jpg',
            },
            {
              'id': 'second-photo',
              'body': '',
              'image_url':
                  '${CampusService.chatPhotoPrefix}direct/sender/peer/second.jpg',
            },
          ]),
          200,
          request: r,
          headers: {'content-type': 'application/json'},
        );
      }
      signed++;
      final paths = List<String>.from(jsonDecode(r.body)['paths']);
      expect(paths, hasLength(2));
      return http.Response(
        jsonEncode(
          unavailable
              ? {'message': 'Unavailable', 'statusCode': '403'}
              : [
                  for (final path in paths)
                    {
                      'path': path,
                      'signedURL':
                          '/object/sign/campus-chat-images/$path?token=synthetic',
                    },
                ],
        ),
        unavailable ? 403 : 200,
        request: r,
        headers: {'content-type': 'application/json'},
      );
    });
    addTearDown(client.dispose);
    final service = CampusService(client: client);
    final rows = await service.messages(peerId: 'akif');
    expect(rows.first['body'], 'Hello');
    expect(rows.last['image_url'], startsWith('https://qa.invalid/'));
    await service.messages(peerId: 'akif');
    expect(signed, 1);
    unavailable = true;
    final offlinePhoto = await CampusService(client: client)
        .messages(peerId: 'akif');
    expect(offlinePhoto.first['body'], 'Hello');
    expect(offlinePhoto.last['image_unavailable'], isTrue);
  });
}
